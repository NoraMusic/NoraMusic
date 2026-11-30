# NoraMusic

NoraMusic 是 Flutter Android 音乐客户端和 Go 云服务的组合。音乐搜索、歌词、封面及播放资源由客户端处理；云服务提供账号、云同步、备份、一起听房间、远程更新和服务端诊断。客户端可以不连接云服务使用本地功能；需要云功能或应用内更新时，在应用中配置自己的服务器地址。

## 功能特性

### 客户端（`mobile/`）

- **本地音乐库**：读取应用下载的歌曲和元数据，管理收藏、自建歌单与收听历史。
- **多平台音源**：酷我、酷狗、咪咕、QQ 音乐、网易云等平台的搜索、榜单、歌单、歌词、封面与音频解析；支持导入自定义音源脚本，并提供握手与请求诊断页面。
- **播放体验**：基于 just_audio 与 audio_service 的后台播放，播放队列、音效与均衡器、封面取色、黑胶舞台、逐行歌词、投屏。
- **下载与缓存**：按规则下载离线音频、封面与歌词缓存、音频文件校验与缓存清理。
- **一起听**：房间创建与邀请、播放状态实时同步、房间聊天。
- **Nora AI 助手**：自然语言找歌与播放控制，支持多厂商 ASR/TTS 的语音对话。
- **主题系统**：深色/浅色主题、动态主题包、玻璃拟态效果与设计令牌体系；主题商店支持在线浏览、下载、校验与升级主题包。
- **NAS 备份**：把本地曲库备份到 SMB 共享目录，可定时执行并保留历史版本。
- **云能力**：账号登录、云同步（收藏/歌单/最近播放）、备份与恢复、应用内检查更新。

### 服务端（`backend/`）

- 账号注册（邀请码门控）与登录态管理。
- 云同步与备份存储（SQLite）。
- 一起听房间的实时同步。
- 更新包签名（Ed25519）与清单分发。
- 对象存储同步（七牛、阿里云 OSS、腾讯云 COS）。
- `/admin/` 管理端：用户管理、注册策略、主题审核、运维诊断。
- 字体子集化等辅助服务。

## 仓库结构

- [`mobile/`](mobile/)：正式 Flutter Android 客户端。
- [`backend/`](backend/)：Go API、SQLite 迁移和维护命令。
- [`design-system/`](design-system/)：设计系统资产。
- [`docs/`](docs/)：项目设计与部署文档，如[云同步设计](docs/noramusic-cloud-sync-design.md)。
- [`skills/`](skills/)：开发技能与审查流程说明，见 [`skills/README.md`](skills/README.md)。
- [`tools/`](tools/)：构建与真机调试辅助脚本。
- [`.github/workflows/`](.github/workflows/)：手动构建与正式发布流水线。

## 客户端架构

`mobile/lib` 按层次组织，UI 不直接访问数据库、网络、播放器或 Android 原生 API：

- `app/`：应用入口、依赖装配与启动引导。
- `routing/`：go_router 路由表与页面注册。
- `designsystem/`：共享组件、动效与设计令牌。
- `theme/`：主题加载、内置主题与 token 体系。
- `domain/`：模型、仓储接口与领域服务（不依赖实现）。
- `data/`：音源适配器、云端/缓存/数据库实现。
- `infrastructure/`：HTTP 与请求调度、Pigeon 平台通道与音源运行时桥接、Drift 持久化、音频路由与音效网关、外部主题/脚本来源。
- `core/`：日志、下载进度等横切能力。
- `features/`：按业务划分的功能模块（player、library、settings、together、agent 等），模块内再分 `presentation` / `application` / `data` / `domain`。

状态管理使用 Riverpod，持久化使用 Drift，网络使用 Dio，播放使用 just_audio 与 audio_service。

## 本地开发

需要 Flutter/Android SDK、JDK 17 和 Go 1.27（版本要求以 [`mobile/pubspec.yaml`](mobile/pubspec.yaml) 与 [`backend/go.mod`](backend/go.mod) 为准）。以下各代码块均从仓库根目录单独执行。

```sh
cd mobile
flutter pub get
flutter run
```

修改 Drift 表定义或 freezed 模型后需要重新生成代码：

```sh
(cd mobile && dart run build_runner build --delete-conflicting-outputs)
```

可以在客户端的“云服务器”页面配置服务端地址。运行本地 Go API 时，`PUBLIC_BASE_URL` 必须填写实际的 HTTPS 公网地址；生产部署应通过 HTTPS 反向代理暴露服务：

```sh
cd backend
PUBLIC_BASE_URL=https://music.example.com go run ./cmd/api
```

iOS 支持 iOS 18 及以上，当前使用演示音源开发。启动、打包和配置说明见 [iOS 开发指南](docs/ios-development.md)。

常用检查与测试：

```sh
(cd mobile && flutter analyze --no-fatal-warnings --no-fatal-infos)
(cd mobile && flutter test)
(cd backend && go test ./...)
```

## Fork 后配置发布

1. 在自己的 GitHub 仓库启用 Actions，把工作流合入默认分支。两条工作流当前都把镜像推送到 `mynora/nora-music`；先将 [Release 工作流](.github/workflows/release.yml) 和[手动构建工作流](.github/workflows/manual-build.yml) 中的 `IMAGE_NAME` 改为自己的 Docker Hub 仓库，例如 `your-user/nora-music`。
2. 为自己的应用生成**长期保存**的 Android release keystore 和 Ed25519 更新签名密钥对；不要复制上游密钥，也不要把密钥文件提交进 Git。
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

**手动构建包：**在 Actions 中打开 **Manual build → Run workflow**，选择可信分支，输入高于该分支 `mobile/pubspec.yaml` 版本的 `X.Y.Z`，例如当前基线 `0.1.0` 对应 `0.1.1`（不加 `v`）。运行页面的 Artifacts 提供 ARM 32/64 位 APK 和更新清单，保留 14 天。镜像只推送 `dev-X.Y.Z-运行ID-重试次数`，不会改动 `latest`。Flutter 静态分析是构建门槛。

**正式发布：**将工作流合入默认分支后，在 GitHub Releases 创建并发布 `vX.Y.Z` Release。工作流执行 Flutter 静态分析，上传两个 APK，并推送 Docker Hub 的 `X.Y.Z` 和 `latest` 标签。版本必须高于分支中的客户端版本；不要为不同 APK 重复使用已发布的版本号。

手动构建也使用正式签名并在容器启动时自动发布更新，因此只能部署到独立测试服务和数据卷。所选分支的代码能访问发布凭据，仅运行可信分支。

## 部署云服务

推荐使用仓库中的 Compose 文件。复制 `.env.example` 为 `.env`，把 `PUBLIC_BASE_URL` 改成局域网地址或反向代理后的 HTTPS 地址，然后执行一次即可：

```sh
cp .env.example .env
docker compose up -d
```

Compose 默认使用已发布的 `mynora/nora-music:latest` 镜像（fork 可在 `.env` 里用 `NORA_IMAGE` 指向自己的镜像）、持久化 `./backend/data`，并以 LAN HTTP 模式启动；执行 `docker compose up -d` 时会检查并拉取新镜像。镜像内 `/opt/noramusic/releases/manifest.json` 是应用更新的来源，服务端直接读取它，不要求先把清单导入数据库。首次打开 `/admin/` 时，如果数据库还没有管理员，会显示一次性注册页；注册时可以选择是否绑定 MFA，绑定时验证器可直接扫描二维码。创建首位管理员后，注册接口永久关闭。公网部署请改为 `NORA_DEPLOY_MODE=public`、`ALLOW_LAN_HTTP=false`，并在入口反向代理中启用 HTTPS。客户端配置此服务地址后会在启动、回到前台和定时轮询时自动检查更新。参与开发请先阅读 [AGENTS.md](AGENTS.md)。
