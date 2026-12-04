package server

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestAccountNicknameKeepsLatestModification(t *testing.T) {
	_, handler, token := newTestAccountServer(t)
	request := func(method, path, body string, updatedAt int64, status int, out any) {
		t.Helper()
		req := httptest.NewRequest(method, path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		if updatedAt > 0 {
			req.Header.Set(nicknameUpdatedAtHeader, strconv.FormatInt(updatedAt, 10))
		}
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != status {
			t.Fatalf("%s %s status=%d body=%s", method, path, rec.Code, rec.Body.String())
		}
		if err := json.Unmarshal(rec.Body.Bytes(), out); err != nil {
			t.Fatal(err)
		}
	}
	type nicknameVersion struct {
		Nickname          string
		NicknameUpdatedAt int64
	}
	put := func(body string, updatedAt int64) nicknameVersion {
		t.Helper()
		var reply struct {
			Data struct{ Account nicknameVersion }
		}
		request(http.MethodPut, "/api/v1/account/nickname", body, updatedAt, http.StatusOK, &reply)
		return reply.Data.Account
	}

	stamp := now() - time.Minute.Milliseconds()
	latest := nicknameVersion{Nickname: "听歌小能手", NicknameUpdatedAt: stamp}
	if got := put(`{"nickname":"  听歌小能手  "}`, stamp); got != latest {
		t.Fatalf("nickname = %+v, want %+v", got, latest)
	}
	if got := put(`{"nickname":"旧设备"}`, stamp-1); got != latest {
		t.Fatalf("older nickname replaced the latest version: %+v", got)
	}
	if got := put(`{"nickname":"同一毫秒"}`, stamp); got != latest {
		t.Fatalf("equal timestamp replaced the saved version: %+v", got)
	}

	var accountReply struct{ Data nicknameVersion }
	request(http.MethodGet, "/api/v1/account", "", 0, http.StatusOK, &accountReply)
	if accountReply.Data != latest {
		t.Fatalf("account returned %+v, want %+v", accountReply.Data, latest)
	}
	var loginReply struct {
		Data struct{ Account nicknameVersion }
	}
	request(http.MethodPost, "/api/v1/auth/login", `{"email":"tester@example.com","password":"password-123456"}`, 0, http.StatusOK, &loginReply)
	if loginReply.Data.Account != latest {
		t.Fatalf("login returned %+v, want %+v", loginReply.Data.Account, latest)
	}
	var avatarReply struct {
		Data struct{ Account nicknameVersion }
	}
	request(http.MethodPut, "/api/v1/account/avatar", `{"kind":"preset","presetId":"moon_indigo"}`, 0, http.StatusOK, &avatarReply)
	if avatarReply.Data.Account != latest {
		t.Fatalf("avatar update changed the nickname: %+v", avatarReply.Data.Account)
	}

	var created struct {
		Data struct {
			Room struct{ RoomID string }
		}
	}
	request(http.MethodPost, "/api/v1/rooms", `{"name":"深夜歌房","type":"multi","joinPolicy":"open","operationId":"test-nickname-room"}`, 0, http.StatusCreated, &created)
	var snapshot struct {
		Data struct{ Members []nicknameVersion }
	}
	request(http.MethodGet, "/api/v1/rooms/"+created.Data.Room.RoomID, "", 0, http.StatusOK, &snapshot)
	if len(snapshot.Data.Members) != 1 || snapshot.Data.Members[0].Nickname != latest.Nickname {
		t.Fatalf("snapshot missed the synced nickname: %+v", snapshot.Data.Members)
	}

	if got := put(`{"nickname":"新设备"}`, stamp+1); got != (nicknameVersion{Nickname: "新设备", NicknameUpdatedAt: stamp + 1}) {
		t.Fatalf("newer nickname was not saved: %+v", got)
	}
	if got := put(`{"nickname":"旧版客户端"}`, 0); got.Nickname != "旧版客户端" || got.NicknameUpdatedAt <= stamp+1 {
		t.Fatalf("legacy edit was not assigned a new timestamp: %+v", got)
	}
}

func TestAccountNicknameValidation(t *testing.T) {
	_, handler, token := newTestAccountServer(t)
	for _, test := range []struct {
		body      string
		updatedAt string
		code      string
	}{
		{`{"nickname":"   "}`, "", "INVALID_NICKNAME"},
		{`{"nickname":"前\n后"}`, "", "INVALID_NICKNAME"},
		{`{"nickname":"` + strings.Repeat("乐", 25) + `"}`, "", "INVALID_NICKNAME"},
		{`{"nickname":"小雅"}`, strconv.FormatInt(now()+time.Hour.Milliseconds(), 10), "INVALID_NICKNAME_UPDATED_AT"},
	} {
		req := httptest.NewRequest(http.MethodPut, "/api/v1/account/nickname", strings.NewReader(test.body))
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set(nicknameUpdatedAtHeader, test.updatedAt)
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), test.code) {
			t.Fatalf("nickname validation status=%d body=%s, want %s", rec.Code, rec.Body.String(), test.code)
		}
	}
}
