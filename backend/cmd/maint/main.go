package main

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"time"

	"github.com/mynora/noramusic/backend/internal/maintenance"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func main() {
	if len(os.Args) < 2 {
		fatal("usage: maint generate-update-key|sign-update|init-admin|reset-admin-mfa|publish-update|publish-bundle [flags]")
	}
	switch os.Args[1] {
	case "generate-update-key":
		public, private, err := ed25519.GenerateKey(rand.Reader)
		if err != nil {
			fatal("generating update key: %v", err)
		}
		encode := func(value []byte) string {
			return base64.StdEncoding.EncodeToString(value)
		}
		printJSON(map[string]string{
			"publicKey":  encode(public),
			"privateKey": encode(private),
		})
		return
	case "sign-update":
		flags := flag.NewFlagSet("sign-update", flag.ExitOnError)
		asset := flags.String("asset", "", "local release asset")
		platform := flags.String("platform", "android", "platform")
		version := flags.String("version", "", "version")
		minVersion := flags.String("min-version", "", "minimum supported version")
		flags.Parse(os.Args[2:])
		privateKey := os.Getenv("UPDATE_SIGNING_PRIVATE_KEY")
		if privateKey == "" {
			fatal("UPDATE_SIGNING_PRIVATE_KEY is required")
		}
		signed, err := maintenance.SignAsset(*asset, *platform, *version, *minVersion, privateKey)
		if err != nil {
			fatal("signing update: %v", err)
		}
		printJSON(signed)
		return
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
	case "reset-admin-mfa":
		flags := flag.NewFlagSet("reset-admin-mfa", flag.ExitOnError)
		email := flags.String("email", "", "administrator email")
		flags.Parse(os.Args[2:])
		if err := maintenance.ResetAdminMFA(ctx, db, *email); err != nil {
			fatal("resetting administrator MFA: %v", err)
		}
	case "publish-update":
		flags := flag.NewFlagSet("publish-update", flag.ExitOnError)
		abi := flags.String("abi", maintenance.ABIUniversal, "Android ABI")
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
			Platform: "android", ABI: *abi, Version: *version, MinVersion: *minVersion,
			SourceFile: *asset, Notes: *notes, Signature: *signature,
			PublicKey: os.Getenv("UPDATE_SIGNING_PUBLIC_KEY"),
		}
		if err := maintenance.PublishUpdate(ctx, db, root, release); err != nil {
			fatal("publishing update: %v", err)
		}
	case "publish-bundle":
		flags := flag.NewFlagSet("publish-bundle", flag.ExitOnError)
		manifest := flags.String("manifest", "", "bundle manifest")
		flags.Parse(os.Args[2:])
		root := os.Getenv("DATA_DIR")
		if root == "" {
			fatal("DATA_DIR is required")
		}
		if *manifest == "" {
			fatal("--manifest is required")
		}
		if err := maintenance.PublishBundle(
			ctx,
			db,
			root,
			*manifest,
			os.Getenv("UPDATE_SIGNING_PUBLIC_KEY"),
		); err != nil {
			fatal("publishing update bundle: %v", err)
		}
	default:
		fatal("unknown maintenance command")
	}
	fmt.Println("done")
}

func printJSON(value any) {
	raw, err := json.Marshal(value)
	if err != nil {
		fatal("encoding JSON: %v", err)
	}
	fmt.Println(string(raw))
}

func fatal(format string, args ...any) {
	fmt.Fprintf(os.Stderr, format+"\n", args...)
	os.Exit(1)
}
