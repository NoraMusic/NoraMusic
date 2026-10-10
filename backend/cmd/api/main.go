package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/server"
	"github.com/mynora/noramusic/backend/internal/storage"
)

// main 启动 NoraMusic 后端 API 进程：加载配置并打开数据库，初始化对象存储、
// 执行启动清理与同步变更裁剪，注册每日维护循环，最后以优雅关闭方式运行 HTTP 服务。
func main() {
	cfg, err := config.Load()
	if err != nil {
		log.Fatal(err)
	}
	db, err := storage.Open(cfg.DatabasePath)
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()
	api := server.New(db, cfg)
	if err = api.InitializeObjectStorage(context.Background()); err != nil {
		log.Printf("object storage initialization failed: %v", err)
	}
	api.SyncObjectStorageOnStart()
	if err = api.Cleanup(); err != nil {
		log.Fatal(err)
	}
	if err = storage.PruneSyncChanges(context.Background(), db, time.Now().Add(-90*24*time.Hour)); err != nil {
		log.Fatal(err)
	}
	// 后台维护循环：每 24 小时裁剪一次超过保留期（90 天）的云同步变更记录。
	maintenanceCtx, stopMaintenance := context.WithCancel(context.Background())
	defer stopMaintenance()
	go func() {
		ticker := time.NewTicker(24 * time.Hour)
		defer ticker.Stop()
		for {
			select {
			case <-maintenanceCtx.Done():
				return
			case <-ticker.C:
				ctx, cancel := context.WithTimeout(maintenanceCtx, time.Minute)
				if err := storage.PruneSyncChanges(ctx, db, time.Now().Add(-90*24*time.Hour)); err != nil {
					log.Printf("sync retention maintenance failed: %v", err)
				}
				cancel()
			}
		}
	}()
	srv := &http.Server{
		Addr: cfg.ListenAddr, Handler: api.Handler(),
		ReadHeaderTimeout: 5 * time.Second, IdleTimeout: 75 * time.Second,
	}
	closed := make(chan error, 1)
	go func() { closed <- srv.ListenAndServe() }()
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGINT, syscall.SIGTERM)
	select {
	case <-signals:
	case err = <-closed:
		if !errors.Is(err, http.ErrServerClosed) {
			log.Fatal(err)
		}
		return
	}
	// 收到 SIGINT/SIGTERM 后依次关闭房间、停止维护循环并优雅关闭 HTTP 服务。
	api.CloseRooms()
	stopMaintenance()
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err = srv.Shutdown(ctx); err != nil {
		log.Print(err)
	}
	if _, err = db.ExecContext(ctx, "PRAGMA wal_checkpoint(TRUNCATE)"); err != nil {
		log.Print(err)
	}
}
