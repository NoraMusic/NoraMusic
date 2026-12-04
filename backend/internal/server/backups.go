package server

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
)

// backupRoot 返回数据目录下存放用户备份文件的根路径。
func backupRoot(dir string) string { return filepath.Join(dir, "backups") }

// cleanupFiles 后台补偿清理：完成删除中（deleting）备份的文件删除并落终态；
// 同时扫描备份目录，清除残留的 .staging-* 临时文件和没有 available 记录
// 对应的孤儿文件。
func (s *Server) cleanupFiles() error {
	root := backupRoot(s.Config.DataDir)
	rows, err := s.DB.Query(`SELECT id,storage_path FROM backups WHERE status='deleting'`)
	if err != nil {
		return err
	}
	// pending 暂存一条待删除备份记录的 id 与磁盘路径，收集完整后统一删文件。
	type pending struct{ id, path string }
	var deleting []pending
	for rows.Next() {
		var item pending
		if err := rows.Scan(&item.id, &item.path); err != nil {
			rows.Close()
			return err
		}
		deleting = append(deleting, item)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return err
	}
	for _, item := range deleting {
		if err := os.Remove(item.path); err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
		if _, err := s.DB.Exec(`UPDATE backups SET status='deleted',updated_at=? WHERE id=?`, now(), item.id); err != nil {
			return err
		}
	}
	users, err := os.ReadDir(root)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	for _, user := range users {
		if !user.IsDir() {
			continue
		}
		files, e := os.ReadDir(filepath.Join(root, user.Name()))
		if e != nil {
			return e
		}
		for _, file := range files {
			path := filepath.Join(root, user.Name(), file.Name())
			if strings.HasPrefix(file.Name(), ".staging-") {
				_ = os.Remove(path)
				continue
			}
			var count int
			e = s.DB.QueryRow(`SELECT COUNT(*) FROM backups WHERE storage_path=? AND status='available'`, path).Scan(&count)
			if e != nil {
				return e
			}
			if count == 0 {
				_ = os.Remove(path)
			}
		}
	}
	return nil
}
