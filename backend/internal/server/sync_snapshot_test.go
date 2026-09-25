package server

import "testing"

func TestSyncSnapshotIsolationAndCursor(t *testing.T) {
	c, _ := setup(t, "snapshot-fixture")
	c.register("snapshot@example.invalid", "snapshot-fixture")
	status, response := c.request("POST", "/api/v1/playlists", map[string]any{
		"operationId": "snapshot-create-1", "title": "Snapshot playlist",
		"description": "", "entries": []any{},
	})
	if status != 201 {
		t.Fatalf("create: %d %v", status, response)
	}
	status, response = c.request("GET", "/api/v1/sync/snapshot", nil)
	if status != 200 {
		t.Fatalf("snapshot: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if len(data["playlists"].([]any)) != 1 || data["cursor"].(float64) <= 0 {
		t.Fatalf("invalid snapshot: %v", data)
	}
	status, response = c.request("POST", "/api/v1/sync", map[string]any{
		"deviceId": "snapshot-test-device", "cursor": data["cursor"], "operations": []any{},
	})
	if status != 200 || len(response["data"].(map[string]any)["changes"].([]any)) != 0 {
		t.Fatalf("snapshot cursor not usable: %d %v", status, response)
	}
	c.register("other@example.invalid", "snapshot-fixture")
	status, response = c.request("GET", "/api/v1/sync/snapshot", nil)
	if status != 200 || len(response["data"].(map[string]any)["playlists"].([]any)) != 0 {
		t.Fatalf("snapshot crossed accounts: %d %v", status, response)
	}
	c.token = ""
	status, response = c.request("GET", "/api/v1/sync/snapshot", nil)
	expectCode(t, status, response, 401, "AUTH_EXPIRED")
}
