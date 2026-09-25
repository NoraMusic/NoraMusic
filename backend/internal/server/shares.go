package server

import (
	"database/sql"
	"encoding/json"
	"errors"
	"html/template"
	"net/http"
	"strings"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
)

type shareInput struct {
	OperationID  string          `json:"operationId"`
	Type         string          `json:"type"`
	TargetID     string          `json:"targetId"`
	Title        string          `json:"title"`
	Snapshot     json.RawMessage `json:"snapshot"`
	AccessPolicy string          `json:"accessPolicy"`
	ExpiresAt    *time.Time      `json:"expiresAt"`
}

func (in shareInput) validate() error {
	if err := requiredOperation(in.OperationID); err != nil {
		return err
	}
	if len(in.Title) < 1 || len(in.Title) > 256 || len(in.TargetID) < 1 || len(in.TargetID) > 600 || len(in.Snapshot) > 128<<10 {
		return fail(400, "INVALID_SHARE")
	}
	if in.Type != "track" && in.Type != "playlist" && in.Type != "album" {
		return fail(400, "INVALID_SHARE")
	}
	if in.AccessPolicy != "public" && in.AccessPolicy != "login_required" {
		return fail(400, "INVALID_SHARE")
	}
	if in.ExpiresAt != nil && !in.ExpiresAt.After(time.Now()) {
		return fail(400, "INVALID_EXPIRY")
	}
	if in.Type == "track" {
		var snap trackSnapshot
		if err := strictJSON(in.Snapshot, &snap); err != nil || validTrack(snap) != nil || snap.Key != in.TargetID {
			return fail(400, "INVALID_SHARE")
		}
	} else {
		var snap struct {
			Title    string  `json:"title"`
			CoverURL *string `json:"coverUrl"`
			Tracks   []struct {
				TrackKey string        `json:"trackKey"`
				Snapshot trackSnapshot `json:"snapshot"`
			} `json:"tracks"`
		}
		if err := strictJSON(in.Snapshot, &snap); err != nil || len(snap.Title) < 1 || len(snap.Title) > 256 || len(snap.Tracks) > 500 {
			return fail(400, "INVALID_SHARE")
		}
		if snap.CoverURL != nil {
			if err := validCover(*snap.CoverURL); err != nil {
				return fail(400, "INVALID_SHARE")
			}
		}
		for _, t := range snap.Tracks {
			if t.TrackKey != t.Snapshot.Key || validTrack(t.Snapshot) != nil {
				return fail(400, "INVALID_SHARE")
			}
		}
	}
	return nil
}

func (s *Server) createShare(w http.ResponseWriter, r *http.Request) error {
	var in shareInput
	if err := decode(r, &in); err != nil {
		return err
	}
	if err := in.validate(); err != nil {
		return err
	}
	uid := current(r).UserID
	hash := requestHash(in)
	var result any
	status := 201
	err := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		old, ok, e := existingOp(r.Context(), tx, "share.create", uid, in.OperationID, hash)
		if e != nil {
			return e
		}
		if ok {
			result = old
			status = 200
			return nil
		}
		sid := id("shr_")
		var expires any
		if in.ExpiresAt != nil {
			expires = in.ExpiresAt.UnixMilli()
		}
		_, e = tx.ExecContext(r.Context(), `INSERT INTO shares(id,creator_id,share_type,target_id,title,snapshot_json,access_policy,status,expires_at,created_at)
		VALUES (?,?,?,?,?,?,?,'active',?,?)`, sid, uid, in.Type, in.TargetID, in.Title, string(in.Snapshot), in.AccessPolicy, expires, now())
		if e != nil {
			return e
		}
		result = map[string]any{"shareId": sid, "publicUrl": config.PublicURL(s.Config.PublicBaseURL, "share", sid), "status": "active", "expiresAt": in.ExpiresAt}
		return storeOp(r.Context(), tx, "share.create", uid, in.OperationID, hash, result)
	})
	if err != nil {
		return err
	}
	respond(w, r, status, result)
	return nil
}

func (s *Server) readShare(r *http.Request) (map[string]any, error) {
	sid, err := pathID(r, "id")
	if err != nil {
		return nil, err
	}
	var creator, kind, target, title, raw, policy, status string
	var expires sql.NullInt64
	err = s.DB.QueryRowContext(r.Context(), `SELECT creator_id,share_type,target_id,title,snapshot_json,access_policy,status,expires_at FROM shares WHERE id=?`, sid).
		Scan(&creator, &kind, &target, &title, &raw, &policy, &status, &expires)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, fail(404, "NOT_FOUND")
	}
	if err != nil {
		return nil, err
	}
	if status != "active" || (expires.Valid && expires.Int64 <= now()) {
		return nil, fail(410, "SHARE_EXPIRED")
	}
	if policy == "login_required" {
		rawBearer := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
		var count int
		err = s.DB.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM sessions s JOIN users u ON u.id=s.user_id
			WHERE s.access_token_hash=? AND s.status='active' AND s.access_expires_at>? AND u.status='active'`,
			digest(rawBearer), now()).Scan(&count)
		if err != nil {
			return nil, err
		}
		if count == 0 {
			return nil, fail(401, "AUTH_EXPIRED")
		}
	}
	return map[string]any{"id": sid, "type": kind, "targetId": target, "title": title, "snapshot": json.RawMessage(raw), "status": status, "publicUrl": config.PublicURL(s.Config.PublicBaseURL, "share", sid)}, nil
}

func (s *Server) getShare(w http.ResponseWriter, r *http.Request) error {
	value, err := s.readShare(r)
	if err != nil {
		return err
	}
	respond(w, r, 200, value)
	return nil
}

var shareTemplate = template.Must(template.New("share").Parse(`<!doctype html><html lang="zh"><meta charset="utf-8"><title>{{.Title}}</title><meta name="viewport" content="width=device-width,initial-scale=1"><h1>{{.Title}}</h1><p>NoraMusic 分享</p></html>`))

func (s *Server) sharePage(w http.ResponseWriter, r *http.Request) error {
	value, err := s.readShare(r)
	if err != nil {
		return err
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")
	return shareTemplate.Execute(w, value)
}

func (s *Server) revokeShare(w http.ResponseWriter, r *http.Request) error {
	sid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	result, err := s.DB.ExecContext(r.Context(), `UPDATE shares SET status='revoked' WHERE id=? AND creator_id=?`, sid, current(r).UserID)
	if err != nil {
		return err
	}
	n, _ := result.RowsAffected()
	if n == 0 {
		return fail(404, "NOT_FOUND")
	}
	w.WriteHeader(204)
	return nil
}
