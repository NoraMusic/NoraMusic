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

// migrations 内嵌 migrations 目录下的全部 SQL 迁移脚本，随二进制一起分发。
//
//go:embed migrations/*.sql
var migrations embed.FS

// Open 打开（必要时创建）SQLite 数据库并返回连接池。
func Open(path string) (*sql.DB, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return nil, err
	}
	// 通过 DSN 下发连接级 pragma，保证池内每个 SQLite 连接都具有一致的
	// WAL、外键和忙等待超时设置。WAL 允许并发读取，同时 SQLite 仍会串行化写入。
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

// Migrate 按文件名顺序应用内嵌的 SQL 迁移脚本，已在 schema_migrations
// 登记的脚本会被跳过；每个脚本在独立事务中执行并记录，失败即回滚。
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

// WithTx 在事务中执行 fn：fn 返回 nil 则提交，返回错误或 panic 时回滚。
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

// Version 返回当前已应用的最新迁移脚本名称（去掉 migrations/ 前缀），
// 数据库尚未有任何迁移时返回 sql.ErrNoRows 错误。
func Version(ctx context.Context, db *sql.DB) (string, error) {
	var version string
	err := db.QueryRowContext(ctx, `SELECT name FROM schema_migrations ORDER BY name DESC LIMIT 1`).Scan(&version)
	return strings.TrimPrefix(version, "migrations/"), err
}

// PruneSyncChanges 删除早于 cutoff 的云同步变更记录，并先把每个用户被裁剪
// 记录的最大 sequence 写入 sync_retention 作为最低支持游标，保证增量同步客户端
// 越过保留期时能得到明确提示而不是静默丢数据。
func PruneSyncChanges(ctx context.Context, db *sql.DB, cutoff time.Time) error {
	cutoffMillis := cutoff.UnixMilli()
	return WithTx(ctx, db, func(tx *sql.Tx) error {
		if _, err := tx.ExecContext(ctx, `INSERT INTO sync_retention(user_id,min_supported_cursor)
			SELECT user_id,MAX(sequence) FROM sync_changes WHERE created_at<? GROUP BY user_id
			ON CONFLICT(user_id) DO UPDATE SET min_supported_cursor=MAX(sync_retention.min_supported_cursor,excluded.min_supported_cursor)`,
			cutoffMillis); err != nil {
			return err
		}
		_, err := tx.ExecContext(ctx, `DELETE FROM sync_changes WHERE created_at<?`, cutoffMillis)
		return err
	})
}
