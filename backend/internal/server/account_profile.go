package server

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	nicknameUpdatedAtHeader = "X-Nora-Nickname-Updated-At"
	maxAccountClockSkew     = 5 * time.Minute
	maxNicknameLength       = 24
)

const accountProfileColumns = `nickname,nickname_updated_at,avatar_kind,avatar_preset,avatar_hash,avatar_mime,avatar_updated_at`

type accountProfile struct {
	Nickname          string
	NicknameUpdatedAt int64
	Avatar            userAvatar
}

func (profile *accountProfile) scanTargets() []any {
	avatar := &profile.Avatar
	return []any{&profile.Nickname, &profile.NicknameUpdatedAt, &avatar.Kind, &avatar.PresetID, &avatar.Hash, &avatar.Mime, &avatar.UpdatedAt}
}

func (s *Server) loadAccountProfile(ctx context.Context, userID string) (accountProfile, error) {
	var profile accountProfile
	err := s.DB.QueryRowContext(ctx, `SELECT `+accountProfileColumns+` FROM users WHERE id=?`, userID).
		Scan(profile.scanTargets()...)
	return profile, err
}

func accountValue(id, email, role string, profile accountProfile) map[string]any {
	return map[string]any{
		"id":                id,
		"email":             email,
		"role":              role,
		"status":            "active",
		"nickname":          profile.Nickname,
		"nicknameUpdatedAt": profile.NicknameUpdatedAt,
		"avatar":            avatarValue(profile.Avatar),
	}
}

// accountEditTime 读取用户修改时的 Unix 毫秒时间戳。旧客户端可省略。
func accountEditTime(r *http.Request, header, invalidCode string) (int64, error) {
	raw := r.Header.Get(header)
	if raw == "" {
		return 0, nil
	}
	updatedAt, err := strconv.ParseInt(raw, 10, 64)
	if err != nil || updatedAt <= 0 || updatedAt > now()+maxAccountClockSkew.Milliseconds() {
		return 0, fail(http.StatusBadRequest, invalidCode)
	}
	return updatedAt, nil
}

// putAccountNickname 按修改时间更新昵称，并返回当前云端资料。
func (s *Server) putAccountNickname(w http.ResponseWriter, r *http.Request) error {
	var input struct {
		Nickname string `json:"nickname"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	nickname := strings.TrimSpace(input.Nickname)
	if nickname == "" || utf8.RuneCountInString(nickname) > maxNicknameLength ||
		strings.ContainsFunc(nickname, func(ch rune) bool { return ch < ' ' || ch == '\x7f' }) {
		return fail(http.StatusBadRequest, "INVALID_NICKNAME")
	}
	updatedAt, err := accountEditTime(r, nicknameUpdatedAtHeader, "INVALID_NICKNAME_UPDATED_AT")
	if err != nil {
		return err
	}
	p := current(r)
	receivedAt := now()
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	// 比较和写入在同一条语句中完成。时间相同时保留已写入的版本。
	_, err = s.DB.ExecContext(ctx, `UPDATE users
		 SET nickname=?, nickname_updated_at=CASE WHEN ?=0 THEN MAX(nickname_updated_at+1, ?) ELSE ? END,
		     updated_at=MAX(updated_at, ?)
		 WHERE id=? AND (?=0 OR nickname_updated_at<?)`,
		nickname, updatedAt, receivedAt, updatedAt, receivedAt, p.UserID, updatedAt, updatedAt)
	if err != nil {
		return err
	}
	profile, err := s.loadAccountProfile(ctx, p.UserID)
	if err != nil {
		return err
	}
	respond(w, r, http.StatusOK, map[string]any{
		"account": accountValue(p.UserID, p.Email, p.Role, profile),
	})
	return nil
}
