//go:build !windows

package server

import "syscall"

func isDiskHealthy(dir string) bool {
	var disk syscall.Statfs_t
	return syscall.Statfs(dir, &disk) == nil
}
