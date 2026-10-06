package server

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"strings"
	"time"
)

type v2Operation struct {
	OperationID string          `json:"operationId"`
	EntityType  string          `json:"entityType"`
	EntityID    string          `json:"entityId"`
	Operation   string          `json:"operation"`
	BaseVersion int64           `json:"baseVersion"`
	Payload     json.RawMessage `json:"payload"`
}
type v2Event struct {
	EventID         string          `json:"eventId"`
	EventType       string          `json:"eventType"`
	TrackKey        string          `json:"trackKey"`
	TrackSnapshot   json.RawMessage `json:"trackSnapshot"`
	OccurredAt      string          `json:"occurredAt"`
	DurationMs      int64           `json:"durationMs"`
	CompletionRatio float64         `json:"completionRatio"`
	SourcePlatform  *string         `json:"sourcePlatform"`
	DeviceID        string          `json:"deviceId"`
}

func validV2JSON(raw []byte) bool {
	var v any
	if json.Unmarshal(raw, &v) != nil {
		return false
	}
	var walk func(any) bool
	walk = func(v any) bool {
		switch x := v.(type) {
		case map[string]any:
			for k, val := range x {
				switch k {
				case "localPath", "playableUrl", "headers", "providerPayload", "scriptCode", "token", "password", "accessToken", "refreshToken":
					return false
				}
				if !walk(val) {
					return false
				}
			}
		case []any:
			for _, i := range x {
				if !walk(i) {
					return false
				}
			}
		}
		return true
	}
	return walk(v)
}
func (s *Server) syncV2Summary(w http.ResponseWriter, r *http.Request) error {
	uid := current(r).UserID
	var entities, events int
	var last sql.NullString
	var cursor sql.NullInt64
	err := s.DB.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM sync_entities WHERE user_id=? AND deleted_at IS NULL`, uid).Scan(&entities)
	if err != nil {
		return err
	}
	if err = s.DB.QueryRowContext(r.Context(), `SELECT COUNT(*),MAX(occurred_at) FROM sync_events WHERE user_id=?`, uid).Scan(&events, &last); err != nil {
		return err
	}
	_ = s.DB.QueryRowContext(r.Context(), `SELECT MAX(version) FROM sync_entities WHERE user_id=?`, uid).Scan(&cursor)
	out := map[string]any{"serverCursor": cursor.Int64, "entityCount": entities, "habitEventCount": events, "retentionDays": 180}
	if last.Valid {
		out["lastEventAt"] = last.String
	}
	respond(w, r, 200, out)
	return nil
}
func (s *Server) syncV2Batch(w http.ResponseWriter, r *http.Request) error {
	var in struct {
		DeviceID            string        `json:"deviceId"`
		Cursor              int64         `json:"cursor"`
		ClientSchemaVersion int           `json:"clientSchemaVersion"`
		Operations          []v2Operation `json:"operations"`
		Events              []v2Event     `json:"events"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	if len(in.DeviceID) < 4 || len(in.DeviceID) > 128 || in.Cursor < 0 || len(in.Operations) > 100 || len(in.Events) > 500 {
		return fail(413, "SYNC_BATCH_TOO_LARGE")
	}
	uid := current(r).UserID
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	ackOps := []string{}
	ackEvents := []string{}
	conflicts := []any{}
	next := in.Cursor
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		for _, op := range in.Operations {
			if op.OperationID == "" || len(op.EntityID) > 128 || (op.Operation != "upsert" && op.Operation != "delete") || len(op.Payload) > 512<<10 || !validV2JSON(op.Payload) {
				return fail(400, "INVALID_SYNC_OPERATION")
			}
			opRaw, _ := json.Marshal(op)
			hash := sha256.Sum256(opRaw)
			h := hex.EncodeToString(hash[:])
			existing, ok, e := existingOp(ctx, tx, "sync-v2", uid, op.OperationID, h)
			if e != nil {
				return e
			}
			if ok {
				_ = existing
				ackOps = append(ackOps, op.OperationID)
				continue
			}
			var version int64
			_ = tx.QueryRowContext(ctx, `SELECT version FROM sync_entities WHERE user_id=? AND entity_type=? AND entity_id=?`, uid, op.EntityType, op.EntityID).Scan(&version)
			if op.Operation == "delete" {
				version++
				_, e = tx.ExecContext(ctx, `INSERT INTO sync_entities(user_id,entity_type,entity_id,version,payload_json,deleted_at,updated_at) VALUES(?,?,?,?,?,?,?) ON CONFLICT(user_id,entity_type,entity_id) DO UPDATE SET version=excluded.version,payload_json=excluded.payload_json,deleted_at=excluded.deleted_at,updated_at=excluded.updated_at`, uid, op.EntityType, op.EntityID, version, "{}", now(), now())
				if e == nil {
					_, e = tx.ExecContext(ctx, `INSERT INTO sync_tombstones(user_id,entity_type,entity_id,version,deleted_at) VALUES(?,?,?,?,?) ON CONFLICT(user_id,entity_type,entity_id) DO UPDATE SET version=excluded.version,deleted_at=excluded.deleted_at`, uid, op.EntityType, op.EntityID, version, now())
				}
			} else {
				version++
				_, e = tx.ExecContext(ctx, `INSERT INTO sync_entities(user_id,entity_type,entity_id,version,payload_json,updated_at) VALUES(?,?,?,?,?,?) ON CONFLICT(user_id,entity_type,entity_id) DO UPDATE SET version=excluded.version,payload_json=excluded.payload_json,deleted_at=NULL,updated_at=excluded.updated_at`, uid, op.EntityType, op.EntityID, version, string(op.Payload), now())
			}
			if e != nil {
				return e
			}
			if e = storeOp(ctx, tx, "sync-v2", uid, op.OperationID, h, map[string]any{"version": version}); e != nil {
				return e
			}
			ackOps = append(ackOps, op.OperationID)
			if version > next {
				next = version
			}
		}
		for _, ev := range in.Events {
			if ev.EventID == "" || len(ev.TrackKey) > 256 || len(ev.TrackSnapshot) > 4<<10 || ev.DurationMs < 0 || ev.CompletionRatio < 0 || ev.CompletionRatio > 1 || !validV2JSON(ev.TrackSnapshot) {
				return fail(400, "INVALID_SYNC_EVENT")
			}
			_, e := tx.ExecContext(ctx, `INSERT OR IGNORE INTO sync_events(user_id,event_id,event_type,track_key,track_snapshot_json,occurred_at,duration_ms,completion_ratio,source_platform,device_id,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)`, uid, ev.EventID, ev.EventType, ev.TrackKey, string(ev.TrackSnapshot), ev.OccurredAt, ev.DurationMs, ev.CompletionRatio, ev.SourcePlatform, ev.DeviceID, now())
			if e != nil {
				return e
			}
			ackEvents = append(ackEvents, ev.EventID)
		}
		_, e := tx.ExecContext(ctx, `INSERT INTO sync_devices(user_id,device_id,cursor,client_schema_version,last_seen_at) VALUES(?,?,?,?,?) ON CONFLICT(user_id,device_id) DO UPDATE SET cursor=MAX(cursor,excluded.cursor),client_schema_version=excluded.client_schema_version,last_seen_at=excluded.last_seen_at`, uid, in.DeviceID, next, in.ClientSchemaVersion, now())
		return e
	})
	if err != nil {
		return err
	}
	respond(w, r, 200, map[string]any{"ackedOperationIds": ackOps, "ackedEventIds": ackEvents, "changes": []any{}, "conflicts": conflicts, "nextCursor": next, "serverTime": time.Now().UTC().Format(time.RFC3339)})
	return nil
}
func (s *Server) syncV2Snapshot(w http.ResponseWriter, r *http.Request) error {
	uid := current(r).UserID
	rows, err := s.DB.QueryContext(r.Context(), `SELECT entity_type,entity_id,version,payload_json,deleted_at FROM sync_entities WHERE user_id=?`, uid)
	if err != nil {
		return err
	}
	defer rows.Close()
	entities := []any{}
	var cursor int64
	for rows.Next() {
		var typ, id, payload string
		var ver int64
		var deleted sql.NullInt64
		if err = rows.Scan(&typ, &id, &ver, &payload, &deleted); err != nil {
			return err
		}
		if ver > cursor {
			cursor = ver
		}
		if !deleted.Valid {
			entities = append(entities, map[string]any{"entityType": typ, "entityId": id, "version": ver, "payload": json.RawMessage(payload)})
		}
	}
	respond(w, r, 200, map[string]any{"cursor": cursor, "entities": entities, "tombstones": []any{}, "schemaVersion": 1})
	return nil
}
func (s *Server) clearV2Habits(w http.ResponseWriter, r *http.Request) error {
	uid := current(r).UserID
	err := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		if _, e := tx.Exec(`DELETE FROM sync_events WHERE user_id=?`, uid); e != nil {
			return e
		}
		_, e := tx.Exec(`DELETE FROM sync_daily_aggregates WHERE user_id=?`, uid)
		return e
	})
	if err != nil {
		return err
	}
	w.WriteHeader(204)
	return nil
}

var _ = strings.TrimSpace
