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
	go api.SyncObjectStorageOnStart()
	if err = api.Cleanup(); err != nil {
		log.Fatal(err)
	}
	if err = storage.PruneSyncChanges(context.Background(), db, time.Now().Add(-90*24*time.Hour)); err != nil {
		log.Fatal(err)
	}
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
