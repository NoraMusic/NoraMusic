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

// main 是运维维护 CLI 入口，按子命令分发：
// generate-update-key 生成 Ed25519 更新签名密钥对；sign-update 对发布资产签名；
// init-admin 初始化管理员账号；reset-admin-mfa 离线重置管理员 MFA；
// publish-update / publish-bundle 将（批量）已签名的更新发布到更新目录与数据库。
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
		minVersion := flags.String("min-version", "", "minimum supported version (v1 only)")
		format := flags.String("format", maintenance.SignatureFormatV1, "signature format: v1 (self-hosted /updates) or v2 (ShipHub)")
		flags.Parse(os.Args[2:])
		privateKey := os.Getenv("UPDATE_SIGNING_PRIVATE_KEY")
		if privateKey == "" {
			fatal("UPDATE_SIGNING_PRIVATE_KEY is required")
		}
		signed, err := maintenance.SignAssetFormat(*asset, *platform, *version, *minVersion, privateKey, *format)
		if err != nil {
			fatal("signing update: %v", err)
		}
		printJSON(signed)
		return
	}
	// 以下子命令需要数据库；签名相关命令可离线执行，提前返回。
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

// printJSON 将值序列化为单行 JSON 并打印到标准输出，供脚本消费。
func printJSON(value any) {
	raw, err := json.Marshal(value)
	if err != nil {
		fatal("encoding JSON: %v", err)
	}
	fmt.Println(string(raw))
}

// fatal 向标准错误输出打印格式化消息并以退出码 1 终止进程。
func fatal(format string, args ...any) {
	fmt.Fprintf(os.Stderr, format+"\n", args...)
	os.Exit(1)
}
