//go:build windows

package server

import "os"

func isDiskHealthy(dir string) bool {
	info, err := os.Stat(dir)
	return err == nil && info.IsDir()
}
