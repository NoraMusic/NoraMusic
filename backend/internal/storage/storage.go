package storage

import (
	"context"
	"database/sql"
	"embed"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	_ "modernc.org/sqlite"
)

//go:embed migrations/*.sql
var migrations embed.FS

func Open(path string) (*sql.DB, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return nil, err
	}
	// Apply connection-local pragmas through the DSN so every pooled SQLite
	// connection has the same WAL, foreign-key, and busy-timeout settings.
	// WAL permits concurrent readers while SQLite still serializes writers.
	dsn := path + "?_pragma=" + url.QueryEscape("journal_mode=WAL") +
		"&_pragma=" + url.QueryEscape("foreign_keys=ON") +
		"&_pragma=" + url.QueryEscape("busy_timeout=5000")
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(4)
	db.SetMaxIdleConns(4)
	db.SetConnMaxLifetime(0)
	if err = Migrate(db); err != nil {
		db.Close()
		return nil, err
	}
	return db, nil
}

func Migrate(db *sql.DB) error {
	if _, err := db.Exec(`CREATE TABLE IF NOT EXISTS schema_migrations (name TEXT PRIMARY KEY, applied_at INTEGER NOT NULL)`); err != nil {
		return err
	}
	files, err := fs.Glob(migrations, "migrations/*.sql")
	if err != nil {
		return err
	}
	sort.Strings(files)
	for _, name := range files {
		var exists int
		err := db.QueryRow(`SELECT 1 FROM schema_migrations WHERE name=?`, name).Scan(&exists)
		if err == nil {
			continue
		}
		if err != sql.ErrNoRows {
			return err
		}
		body, err := migrations.ReadFile(name)
		if err != nil {
			return err
		}
		tx, err := db.Begin()
		if err != nil {
			return err
		}
		if _, err = tx.Exec(string(body)); err == nil {
			_, err = tx.Exec(`INSERT INTO schema_migrations VALUES (?,?)`, name, time.Now().UnixMilli())
		}
		if err != nil {
			tx.Rollback()
			return fmt.Errorf("%s: %w", name, err)
		}
		if err = tx.Commit(); err != nil {
			return err
		}
	}
	return nil
}

func WithTx(ctx context.Context, db *sql.DB, fn func(*sql.Tx) error) error {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err := fn(tx); err != nil {
		return err
	}
	return tx.Commit()
}

func Version(ctx context.Context, db *sql.DB) (string, error) {
	var version string
	err := db.QueryRowContext(ctx, `SELECT name FROM schema_migrations ORDER BY name DESC LIMIT 1`).Scan(&version)
	return strings.TrimPrefix(version, "migrations/"), err
}

func PruneSyncChanges(ctx context.Context, db *sql.DB, cutoff time.Time) error {
	return WithTx(ctx, db, func(tx *sql.Tx) error {
		rows, err := tx.QueryContext(ctx, `SELECT user_id,MAX(sequence) FROM sync_changes WHERE created_at<? GROUP BY user_id`, cutoff.UnixMilli())
		if err != nil {
			return err
		}
		type watermark struct {
			user string
			seq  int64
		}
		var watermarks []watermark
		for rows.Next() {
			var value watermark
			if err := rows.Scan(&value.user, &value.seq); err != nil {
				rows.Close()
				return err
			}
			watermarks = append(watermarks, value)
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return err
		}
		for _, value := range watermarks {
			if _, err := tx.ExecContext(ctx, `INSERT INTO sync_retention(user_id,min_supported_cursor) VALUES (?,?)
				ON CONFLICT(user_id) DO UPDATE SET min_supported_cursor=MAX(sync_retention.min_supported_cursor,excluded.min_supported_cursor)`,
				value.user, value.seq); err != nil {
				return err
			}
		}
		_, err = tx.ExecContext(ctx, `DELETE FROM sync_changes WHERE created_at<?`, cutoff.UnixMilli())
		return err
	})
}

// PruneSyncEvents keeps recent event details while retaining daily aggregates.
func PruneSyncEvents(ctx context.Context, db *sql.DB, cutoff time.Time) error {
	return WithTx(ctx, db, func(tx *sql.Tx) error {
		rows, err := tx.QueryContext(ctx, `SELECT user_id,event_type,track_key,occurred_at,duration_ms,completion_ratio,COALESCE(source_platform,'') FROM sync_events WHERE occurred_at<?`, cutoff.UTC().Format(time.RFC3339))
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			var user, eventType, track, occurred, platform string
			var duration int64
			var ratio float64
			if err := rows.Scan(&user, &eventType, &track, &occurred, &duration, &ratio, &platform); err != nil {
				return err
			}
			day := occurred
			if len(day) >= 10 {
				day = day[:10]
			}
			completed, skipped := 0, 0
			if eventType == "completed" {
				completed = 1
			}
			if eventType == "skipped" || eventType == "failed_skip" {
				skipped = 1
			}
			if _, err := tx.ExecContext(ctx, `INSERT INTO sync_daily_aggregates(user_id,day,track_key,artist_key,source_platform,play_count,listened_ms,completed_count,skipped_count) VALUES(?,?,?,?,?,1,?,?,?) ON CONFLICT(user_id,day,track_key,artist_key,source_platform) DO UPDATE SET play_count=play_count+1,listened_ms=listened_ms+excluded.listened_ms,completed_count=completed_count+excluded.completed_count,skipped_count=skipped_count+excluded.skipped_count`, user, day, track, "", platform, duration, completed, skipped); err != nil {
				return err
			}
		}
		if err := rows.Err(); err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `DELETE FROM sync_events WHERE occurred_at<?`, cutoff.UTC().Format(time.RFC3339))
		return err
	})
}
