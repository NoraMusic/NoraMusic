package main

import (
	"context"
	"flag"
	"fmt"
	"os"
	"time"

	"github.com/mynora/noramusic/backend/internal/maintenance"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func main() {
	if len(os.Args) < 2 {
		fatal("usage: maint init-admin|publish-update [flags]")
	}
	dbPath := os.Getenv("DATABASE_PATH")
	if dbPath == "" {
		fatal("DATABASE_PATH is required")
	}
	db, err := storage.Open(dbPath)
	if err != nil {
		fatal("opening database: %v", err)
	}
	defer db.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	switch os.Args[1] {
	case "init-admin":
		flags := flag.NewFlagSet("init-admin", flag.ExitOnError)
		email := flags.String("email", "", "administrator email")
		flags.Parse(os.Args[2:])
		password := os.Getenv("ADMIN_BOOTSTRAP_PASSWORD")
		if password == "" {
			fatal("ADMIN_BOOTSTRAP_PASSWORD is required; inject it through a deployment secret")
		}
		if err := maintenance.InitAdmin(ctx, db, *email, password); err != nil {
			fatal("initializing administrator: %v", err)
		}
	case "publish-update":
		flags := flag.NewFlagSet("publish-update", flag.ExitOnError)
		version := flags.String("version", "", "version")
		minVersion := flags.String("min-version", "", "minimum supported version")
		asset := flags.String("asset", "", "local release asset")
		notes := flags.String("notes", "", "release notes")
		signature := flags.String("signature", "", "base64 Ed25519 signature")
		flags.Parse(os.Args[2:])
		root := os.Getenv("DATA_DIR")
		if root == "" {
			fatal("DATA_DIR is required")
		}
		release := maintenance.Release{
			Platform: "android", Version: *version, MinVersion: *minVersion,
			SourceFile: *asset, Notes: *notes, Signature: *signature,
			PublicKey: os.Getenv("UPDATE_SIGNING_PUBLIC_KEY"),
		}
		if err := maintenance.PublishUpdate(ctx, db, root, release); err != nil {
			fatal("publishing update: %v", err)
		}
	default:
		fatal("unknown maintenance command")
	}
	fmt.Println("done")
}

func fatal(format string, args ...any) {
	fmt.Fprintf(os.Stderr, format+"\n", args...)
	os.Exit(1)
}
