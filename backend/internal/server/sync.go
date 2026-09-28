package server

import (
	"context"
	"database/sql"
	"encoding/json"
	"net/http"
	"strings"
	"time"
)

// The cursor and playlist set are read in one SQLite transaction. Clients keep
// their outbox and use this only to replace the server-owned mirror.
func (s *Server) syncSnapshot(w http.ResponseWriter, r *http.Request) error {
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	uid := current(r).UserID
	var encoded []byte
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		var cursor int64
		if err := tx.QueryRowContext(ctx, `SELECT MAX(
			COALESCE((SELECT MAX(sequence) FROM sync_changes WHERE user_id=?),0),
			COALESCE((SELECT min_supported_cursor FROM sync_retention WHERE user_id=?),0))`,
			uid, uid).Scan(&cursor); err != nil {
			return err
		}
		rows, err := tx.QueryContext(ctx, `SELECT id FROM playlists WHERE owner_id=? ORDER BY id`, uid)
		if err != nil {
			return err
		}
		var ids []string
		for rows.Next() {
			var id string
			if err = rows.Scan(&id); err != nil {
				rows.Close()
				return err
			}
			ids = append(ids, id)
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return err
		}
		values := []json.RawMessage{}
		total := 0
		for _, id := range ids {
			value, err := s.readPlaylist(ctx, tx, uid, id)
			if err != nil {
				return err
			}
			raw, err := json.Marshal(value)
			if err != nil {
				return err
			}
			total += len(raw)
			if total > 15<<20 {
				return fail(413, "SYNC_SNAPSHOT_TOO_LARGE")
			}
			values = append(values, raw)
		}
		encoded, err = json.Marshal(map[string]any{"playlists": values, "cursor": cursor})
		return err
	})
	if err != nil {
		return err
	}
	respond(w, r, 200, json.RawMessage(encoded))
	return nil
}

type syncOperation struct {
	OperationID string          `json:"operationId"`
	Type        string          `json:"type"`
	EntityID    string          `json:"entityId"`
	BaseVersion int64           `json:"baseVersion"`
	Payload     json.RawMessage `json:"payload"`
}

func (s *Server) sync(w http.ResponseWriter, r *http.Request) error {
	var in struct {
		DeviceID   string          `json:"deviceId"`
		Cursor     int64           `json:"cursor"`
		Operations []syncOperation `json:"operations"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	if len(in.DeviceID) < 4 || len(in.DeviceID) > 128 || in.Cursor < 0 || len(in.Operations) > 50 {
		return fail(400, "INVALID_SYNC_REQUEST")
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	uid := current(r).UserID
	acked := []string{}
	conflicts := []any{}
	links := []any{}
	changes := []any{}
	next := in.Cursor
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		localIDs := map[string]string{}
		var floor int64
		e := tx.QueryRowContext(ctx, `SELECT min_supported_cursor FROM sync_retention WHERE user_id=?`, uid).Scan(&floor)
		if e != nil && e != sql.ErrNoRows {
			return e
		}
		if in.Cursor < floor {
			return fail(409, "SYNC_CURSOR_EXPIRED")
		}
		var latest sql.NullInt64
		if e := tx.QueryRowContext(ctx, `SELECT MAX(sequence) FROM sync_changes WHERE user_id=?`, uid).Scan(&latest); e != nil {
			return e
		}
		if latest.Valid && in.Cursor > latest.Int64 || !latest.Valid && in.Cursor > floor {
			return fail(400, "INVALID_CURSOR")
		}
		for _, op := range in.Operations {
			if e = requiredOperation(op.OperationID); e != nil {
				return e
			}
			if len(op.Payload) > 512<<10 || len(op.EntityID) > 128 {
				return fail(400, "INVALID_SYNC_OPERATION")
			}
			hash := requestHash(op)
			result, exists, err := existingOp(ctx, tx, "sync", uid, op.OperationID, hash)
			if err != nil {
				return err
			}
			if exists {
				acked = append(acked, op.OperationID)
				if op.Type == "playlist.create" {
					var receipt struct {
						ID string `json:"id"`
					}
					if err := json.Unmarshal(result, &receipt); err != nil {
						return err
					}
					links = append(links, map[string]any{"localId": op.EntityID, "remoteId": receipt.ID})
					localIDs[op.EntityID] = receipt.ID
				}
				continue
			}
			remoteID := op.EntityID
			switch op.Type {
			case "playlist.create":
				if op.EntityID == "" || op.BaseVersion != 0 {
					return fail(400, "INVALID_SYNC_OPERATION")
				}
				var payload playlistInput
				if err := strictJSON(op.Payload, &payload); err != nil {
					return fail(400, "INVALID_SYNC_OPERATION")
				}
				payload.OperationID = op.OperationID
				if err := payload.validate(); err != nil {
					return err
				}
				remoteID = id("pl_")
				if _, err := tx.ExecContext(ctx, `INSERT INTO playlists(id,owner_id,title,description,version,created_at,updated_at)
					VALUES (?,?,?,?,1,?,?)`, remoteID, uid, strings.TrimSpace(payload.Title), payload.Description, now(), now()); err != nil {
					return err
				}
				if err := s.replaceEntries(ctx, tx, remoteID, payload.Entries); err != nil {
					return err
				}
				links = append(links, map[string]any{"localId": op.EntityID, "remoteId": remoteID})
				localIDs[op.EntityID] = remoteID
			case "playlist.rename", "playlist.update", "playlist.delete":
				if mapped := localIDs[remoteID]; mapped != "" {
					remoteID = mapped
				}
				var version int64
				err := tx.QueryRowContext(ctx, `SELECT version FROM playlists WHERE id=? AND owner_id=?`, remoteID, uid).Scan(&version)
				if err == sql.ErrNoRows {
					err = tx.QueryRowContext(ctx, `SELECT version FROM sync_changes
						WHERE user_id=? AND entity_type='playlist' AND entity_id=? AND operation='delete'
						ORDER BY sequence DESC LIMIT 1`, uid, remoteID).Scan(&version)
					if err == sql.ErrNoRows {
						return fail(404, "NOT_FOUND")
					}
					if err != nil {
						return err
					}
					conflicts = append(conflicts, map[string]any{
						"operationId": op.OperationID, "entityId": remoteID, "serverVersion": version, "deleted": true,
					})
					continue
				}
				if err != nil {
					return err
				}
				if version != op.BaseVersion {
					conflicts = append(conflicts, map[string]any{"operationId": op.OperationID, "entityId": remoteID, "serverVersion": version})
					continue
				}
				if op.Type == "playlist.delete" {
					if len(op.Payload) != 0 && string(op.Payload) != "{}" {
						return fail(400, "INVALID_SYNC_OPERATION")
					}
					if _, err := tx.ExecContext(ctx, `DELETE FROM playlists WHERE id=?`, remoteID); err != nil {
						return err
					}
				} else if op.Type == "playlist.rename" {
					var payload struct {
						Title string `json:"title"`
					}
					if err := strictJSON(op.Payload, &payload); err != nil || len(strings.TrimSpace(payload.Title)) == 0 || len(payload.Title) > 256 {
						return fail(400, "INVALID_SYNC_OPERATION")
					}
					if _, err := tx.ExecContext(ctx, `UPDATE playlists SET title=?,version=version+1,updated_at=? WHERE id=?`,
						strings.TrimSpace(payload.Title), now(), remoteID); err != nil {
						return err
					}
				} else {
					var payload playlistInput
					if err := strictJSON(op.Payload, &payload); err != nil {
						return fail(400, "INVALID_SYNC_OPERATION")
					}
					payload.OperationID = op.OperationID
					if err := payload.validate(); err != nil {
						return err
					}
					if _, err := tx.ExecContext(ctx, `UPDATE playlists SET title=?,description=?,version=version+1,updated_at=? WHERE id=?`,
						strings.TrimSpace(payload.Title), payload.Description, now(), remoteID); err != nil {
						return err
					}
					if err := s.replaceEntries(ctx, tx, remoteID, payload.Entries); err != nil {
						return err
					}
				}
			default:
				return fail(400, "INVALID_SYNC_OPERATION")
			}
			var change any
			kind := "upsert"
			version := op.BaseVersion + 1
			if op.Type == "playlist.delete" {
				kind = "delete"
				change = map[string]any{"id": remoteID}
			} else {
				change, err = s.readPlaylist(ctx, tx, uid, remoteID)
				if err != nil {
					return err
				}
			}
			if err := writeChange(ctx, tx, uid, "playlist", remoteID, kind, version, change); err != nil {
				return err
			}
			if err := storeOp(ctx, tx, "sync", uid, op.OperationID, hash, map[string]any{"id": remoteID}); err != nil {
				return err
			}
			acked = append(acked, op.OperationID)
		}
		rows, err := tx.QueryContext(ctx, `SELECT sequence,entity_type,entity_id,operation,version,payload_json FROM sync_changes WHERE user_id=? AND sequence>? ORDER BY sequence LIMIT 100`, uid, in.Cursor)
		if err != nil {
			return err
		}
		for rows.Next() {
			var seq, version int64
			var kind, id, op, payload string
			if e = rows.Scan(&seq, &kind, &id, &op, &version, &payload); e != nil {
				rows.Close()
				return e
			}
			changes = append(changes, map[string]any{"sequence": seq, "entityType": kind, "entityId": id, "operation": op, "version": version, "payload": json.RawMessage(payload)})
			next = seq
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `INSERT INTO sync_cursors(user_id,device_id,cursor,updated_at) VALUES (?,?,?,?)
			ON CONFLICT(user_id,device_id) DO UPDATE SET cursor=MAX(sync_cursors.cursor,excluded.cursor),updated_at=excluded.updated_at`,
			uid, in.DeviceID, next, now())
		return err
	})
	if err != nil {
		return err
	}
	respond(w, r, 200, map[string]any{"ackedOperationIds": acked, "entityLinks": links, "changes": changes, "conflicts": conflicts, "nextCursor": next})
	return nil
}
