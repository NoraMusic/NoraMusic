package server

import "testing"

func TestCompareVersions(t *testing.T) {
	for _, tc := range []struct {
		current, available string
		want               int
	}{
		{"1.0.0", "1.2.0", -1},
		{"1.2.0", "1.2.0", 0},
		{"2.0.0", "1.9.9", 1},
		{"1.10.0", "1.9.0", 1},
	} {
		got, err := compareVersions(tc.current, tc.available)
		if err != nil || got != tc.want {
			t.Errorf("%s vs %s: got %d, %v", tc.current, tc.available, got, err)
		}
	}
	if _, err := compareVersions("1.x.0", "2.0.0"); err == nil {
		t.Fatal("accepted invalid version")
	}
}

func TestRoomHubConnectionLimit(t *testing.T) {
	hub := newRoomHub()
	var clients []*roomClient
	for range 4 {
		client := &roomClient{user: "same-user", room: "room-1"}
		if !hub.add(client) {
			t.Fatal("rejected a permitted connection")
		}
		clients = append(clients, client)
	}
	extra := &roomClient{user: "same-user", room: "room-2"}
	if hub.add(extra) {
		t.Fatal("accepted more than four connections")
	}
	hub.remove(clients[0])
	if !hub.add(extra) {
		t.Fatal("did not release the connection slot")
	}
}
