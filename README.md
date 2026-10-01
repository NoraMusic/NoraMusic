# NoraMusic

NoraMusic 是 Flutter Android 音乐客户端和 Go 云服务的组合。音乐搜索、歌词、封面及播放资源由客户端处理；云服务提供账号、云歌单、同步、分享、备份、一起听和应用更新。客户端可以不连接云服务使用本地功能；需要云功能或应用内更新时，在应用中配置自己的服务器地址。

## 仓库结构

- [`mobile/`](mobile/)：正式 Flutter Android 客户端。
- [`backend/`](backend/)：Go API、SQLite 迁移和维护命令。
- [`prototype/android-prototype/`](prototype/android-prototype/)：交互与行为参考原型，不是正式发布入口。
- [`docs/`](docs/)：项目设计与部署文档；发布细节见[发布与自动更新](docs/发布与自动更新.md)。

## 本地开发

需要 Flutter/Android SDK、JDK 17 和 Go 1.27（版本要求以 [`mobile/pubspec.yaml`](mobile/pubspec.yaml) 与 [`backend/go.mod`](backend/go.mod) 为准）。以下各代码块均从仓库根目录单独执行。

```sh
cd mobile
flutter pub get
flutter run
```

可以在客户端的“云服务器”页面配置服务端地址。运行本地 Go API 时，`PUBLIC_BASE_URL` 必须填写实际的 HTTPS 公网地址；生产部署应通过 HTTPS 反向代理暴露服务：

```sh
cd backend
PUBLIC_BASE_URL=https://music.example.com go run ./cmd/api
```

常用检查：

```sh
(cd backend && go test ./...)
(cd mobile && flutter analyze --no-fatal-warnings --no-fatal-infos)
(cd mobile && flutter test test/cloud/update_test.dart)
```

## Fork 后配置发布

1. 在自己的 GitHub 仓库启用 Actions，把工作流合入默认分支。两条工作流当前都把镜像推送到 `mynora/nora-music`；先将 [Release 工作流](.github/workflows/release.yml) 和[手动构建工作流](.github/workflows/manual-build.yml) 中的 `IMAGE_NAME` 改为自己的 Docker Hub 仓库，例如 `your-user/nora-music`。
2. 为自己的应用生成**长期保存**的 Android release keystore 和 Ed25519 更新签名密钥对。按[密钥生成说明](docs/发布与自动更新.md#一次性生成密钥)操作；不要复制上游密钥，也不要把密钥文件提交进 Git。
3. 在 **Settings → Secrets and variables → Actions → Repository secrets** 中配置：

   | Secret | 用途 |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | keystore 文件的 Base64 内容 |
   | `ANDROID_KEYSTORE_PASSWORD` | keystore 密码 |
   | `ANDROID_KEY_ALIAS` | keystore 中的签名别名 |
   | `ANDROID_KEY_PASSWORD` | 该别名的私钥密码 |
   | `UPDATE_SIGNING_PRIVATE_KEY` | Ed25519 私钥的 Base64 内容 |
   | `DOCKERHUB_USERNAME` | 自己的 Docker Hub 用户名 |
   | `DOCKERHUB_TOKEN` | 有镜像推送权限的 Docker Hub Token |

4. 在同页的 **Repository variables**（不是 Secrets）中配置 `NORA_UPDATE_PUBLIC_KEY`：与上述更新私钥配对的 Ed25519 公钥 Base64。可选变量 `NORA_MIN_SUPPORTED_VERSION` 默认为 `0.1.0`。同名 Secret 不会代替 Variable。

所有发布 APK 都使用同一 Android 证书，后续才能覆盖安装；改变更新公钥也会影响旧客户端对新更新的验证。若 fork 要作为与上游并存的独立应用，还须调整 Android `applicationId`、原生包名和相关应用标识；仅换签名但保留上游包名的 APK 不能覆盖安装上游 APK。

## 构建 APK 与镜像

**手动测试包：**在 Actions 中打开 **Manual build → Run workflow**，选择可信分支，输入高于该分支 `mobile/pubspec.yaml` 版本的 `X.Y.Z`，例如当前基线 `0.1.0` 对应 `0.1.1`（不加 `v`）。运行页面的 Artifacts 提供 ARM 32/64 位 APK 和更新清单，保留 14 天。镜像只推送 `dev-X.Y.Z-运行ID-重试次数`，不会改动 `latest`。Go 测试、Flutter 分析及更新测试是构建门槛；完整 Flutter 测试会报告结果，但不阻断测试镜像。

**正式发布：**将工作流合入默认分支后，在 GitHub Releases 创建并发布 `vX.Y.Z` Release。工作流上传两个 APK，并推送 Docker Hub 的 `X.Y.Z` 和 `latest` 标签。正式流程要求完整 `flutter test` 通过。版本必须高于分支中的客户端版本；不要为不同 APK 重复使用已发布的版本号。

手动构建也使用正式签名并在容器启动时自动发布更新，因此只能部署到独立测试服务和数据卷。所选分支的代码能访问发布凭据，仅运行可信分支。

## 部署云服务

推荐使用仓库中的 Compose 文件。复制 `.env.example` 为 `.env`，把 `PUBLIC_BASE_URL` 改成局域网地址或反向代理后的 HTTPS 地址，然后执行一次即可：

```sh
cp .env.example .env
docker compose up -d
```

Compose 默认使用已发布的 `mynora/nora-music:latest` 镜像、持久化 `./backend/data`，并以 LAN HTTP 模式启动；执行 `docker compose up -d` 时会检查并拉取新镜像。镜像内 `/opt/noramusic/releases/manifest.json` 是应用更新的来源，服务端直接读取它，不要求先把清单导入数据库。首次打开 `/admin/` 时，如果数据库还没有管理员，会显示一次性注册页；注册时可以选择是否绑定 MFA，绑定时验证器可直接扫描二维码。创建首位管理员后，注册接口永久关闭。公网部署请改为 `NORA_DEPLOY_MODE=public`、`ALLOW_LAN_HTTP=false`，并在入口反向代理中启用 HTTPS。客户端配置此服务地址后会在启动、回到前台和定时轮询时自动检查更新。更多发布、签名与升级注意事项见[发布与自动更新](docs/发布与自动更新.md)；参与开发请先阅读 [AGENTS.md](AGENTS.md)。
