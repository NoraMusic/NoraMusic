# NoraMusic

NoraMusic 是由 **Flutter 移动端客户端** 与 **Go 自托管云服务** 组成的跨端音乐项目。音乐搜索、歌词、封面与播放资源解析全部在客户端完成；云服务负责账号认证、跨设备云同步、数据备份、「一起听」实时房间、签名更新分发与后台运维诊断。

客户端支持完全离线或无云端独立运行；连接自建服务端后，即可与 [NoraMusic-Desktop](https://github.com/NoraMusic/NoraMusic-Desktop) 共享账号、歌单、收藏与一起听体验。

---

## 目录

- [功能特性](#功能特性)
- [仓库结构](#仓库结构)
- [客户端架构](#客户端架构)
- [本地开发](#本地开发)
- [部署云服务](#部署云服务)
- [Fork 后配置发布](#fork-后配置发布)
- [构建 APK 与镜像](#构建-apk-与镜像)
- [NoraMusic 生态](#noramusic-生态)
- [致谢与参考](#致谢与参考)

---

## 功能特性

### 移动端客户端（`mobile/`）

- **本地音乐库与歌单**：扫描与管理离线下载曲目及元数据，支持收藏（跨端保持最新优先）、自建歌单（支持拖拽排序与云同步）与最近播放记录。
- **多平台音源与自定义脚本**：支持酷我、酷狗、咪咕、QQ 音乐、网易云等平台的搜索、榜单、歌单、歌词、封面与音频解析；支持导入自定义音源脚本、检测脚本更新提醒、LX 曲目绑定跨端同步，并提供握手与请求诊断页面。
- **沉浸式播放体验**：基于 `just_audio` 与 `audio_service` 实现后台播放、播放队列、音效与均衡器、封面取色、帧驱动黑胶舞台、逐行歌词、投屏与全局字体缩放。
- **离线下载与 NAS 备份**：支持按规则下载离线音频、封面与歌词缓存及完整性校验清理；支持将本地曲库定时备份至 SMB 共享目录并保留历史版本。
- **一起听**：支持房间创建与邀请、播放状态与进度实时同步及房间内聊天。
- **Nora AI 助手**：位于发现页入口，支持自然语言找歌与播放控制，并可接入多厂商 ASR / TTS 进行语音对话。
- **主题系统**：内置深/浅色模式、动态玻璃拟态与设计令牌体系，完整支持 `.noratheme` 主题包（播放页背景、自定义字体与视觉定制）及在线主题商店浏览、校验与更新。
- **云端能力与更新**：账号登录与头像裁剪同步、收藏/歌单/最近播放云同步、备份与恢复，以及基于 Ed25519 签名的应用内检查更新（兼容自托管更新清单与 ShipHub 分发）。
- **iOS 支持**：支持 iOS 18 及以上系统（当前默认使用演示音源开发，详见 [iOS 开发指南](docs/ios-development.md)）。

### 云端服务（`backend/`）

- **账号与会话**：邀请码门控注册、登录态与用户会话活动管理、头像预设与同步。
- **云同步与备份**：基于 SQLite 持久化用户的收藏、歌单（含排序）、最近播放与曲目绑定数据。
- **一起听房间**：基于 WebSocket 的低延迟房间状态与消息同步。
- **签名更新分发**：内置 Ed25519 更新包签名校验与清单分发，支持对接 ShipHub 签名格式。
- **对象存储同步**：支持七牛云、阿里云 OSS、腾讯云 COS（落库凭证支持 AES-256 主密钥加密）。
- **管理后台（`/admin/`）**：提供用户与会话管理、注册策略、主题审核、运维诊断与字体子集化等辅助服务。

---

## 仓库结构

| 路径 | 说明 |
| --- | --- |
| [`mobile/`](mobile/) | Flutter 移动端客户端（Android 正式构建 + iOS 18+ 开发支持） |
| [`backend/`](backend/) | Go API 服务、SQLite 迁移、管理后台与维护命令（`cmd/api`、`cmd/maint`） |
| [`design-system/`](design-system/) | 设计系统资产与规范 |
| [`docs/`](docs/) | 架构、云同步、iOS、车机、桌面端规划与热功耗排查文档 |
| [`skills/`](skills/) | 开发技能与代码审查流程说明，见 [`skills/README.md`](skills/README.md) |
| [`tools/`](tools/) | 构建与真机调试辅助脚本 |
| [`.github/workflows/`](.github/workflows/) | 手动测试构建（`manual-build.yml`）与正式发布流水线（`release.yml`） |

常用设计文档：
- [云同步设计](docs/noramusic-cloud-sync-design.md)
- [iOS 开发指南](docs/ios-development.md)
- [桌面端产品需求](docs/noramusic-desktop-requirements.md) · [桌面端架构稿](docs/noramusic-desktop-architecture.md)
- [车机模式设计](docs/noramusic-car-mode-design.md)

---

## 客户端架构

`mobile/lib` 采用清晰的分层设计，UI 层不直接依赖数据库、网络、播放器或 Android 原生 API：

```text
mobile/lib/
├── app/            # 应用入口、依赖装配与启动引导
├── routing/        # go_router 路由表与页面注册
├── designsystem/   # 共享组件、动效与设计令牌
├── theme/          # 主题加载、内置主题与 Token 体系
├── domain/         # 领域模型、仓储接口与领域服务（不依赖实现）
├── data/           # 音源适配器、云端/缓存/数据库仓储实现
├── infrastructure/ # HTTP 调度、Pigeon 平台通道、音源运行时、Drift 持久化、音效网关
├── core/           # 日志、下载进度等横切能力
└── features/       # 业务模块（player、library、settings、together、agent 等）
                    # 各模块内再分 presentation / application / data / domain
```

核心技术栈：状态管理 **Riverpod**、本地持久化 **Drift**、网络 **Dio**、播放 **just_audio** + **audio_service**、路由 **go_router**。

---

## 本地开发

### 环境要求

- **Flutter / Dart SDK**、**Android SDK** 与 **JDK 17**（具体版本约束以 [`mobile/pubspec.yaml`](mobile/pubspec.yaml) 为准）
- **Go 1.27**（以 [`backend/go.mod`](backend/go.mod) 为准）

### 运行客户端

```sh
cd mobile
flutter pub get
flutter run
```

修改 Drift 表结构或 Freezed / JSON 模型后，重新生成代码：

```sh
(cd mobile && dart run build_runner build --delete-conflicting-outputs)
```

### 运行本地 Go 云服务

可在客户端的「云服务器」页面填入服务端地址。默认以公网安全策略校验 `PUBLIC_BASE_URL`（须为 HTTPS），生产环境应配合 HTTPS 反向代理部署：

```sh
cd backend
PUBLIC_BASE_URL=https://music.example.com go run ./cmd/api
```

### 常用开发检查

```sh
(cd mobile && flutter analyze --no-fatal-warnings --no-fatal-infos)
(cd backend && go build ./...)
```

---

## 部署云服务

推荐使用仓库根目录的 [`docker-compose.yml`](docker-compose.yml)。复制环境变量模板并按需修改后启动：

```sh
cp .env.example .env
docker compose up -d
```

升级到最新镜像：

```sh
docker compose pull noramusic-backend && docker compose up -d
```

关键说明：
- **镜像与数据卷**：默认使用 `mynora/nora-music:latest`（Fork 用户可在 `.env` 中通过 `NORA_IMAGE` 替换为自己的镜像），数据持久化在 Docker 命名卷 `noramusic-data`（也可改为非 SMB/NFS 的本地目录绑定挂载）。
- **局域网 vs 公网模式**：默认以局域网 HTTP 模式（`NORA_DEPLOY_MODE=lan`、`ALLOW_LAN_HTTP=true`）启动；公网部署请改为 `NORA_DEPLOY_MODE=public`、`ALLOW_LAN_HTTP=false`，将 `PUBLIC_BASE_URL` 设为反代后的 HTTPS 地址，并按需配置 `TRUSTED_PROXY_CIDRS` 与 `NORA_OSS_ENCRYPTION_KEY`。
- **初始化管理员**：首次打开 `/admin/` 时，若数据库尚未存在管理员，将进入一次性注册页（可选扫码绑定 MFA 验证器）；首位管理员创建后注册入口永久关闭。
- **内置更新清单**：镜像内 `/opt/noramusic/releases/manifest.json` 作为服务端默认应用更新来源，客户端配置服务地址后会自动检查更新。

---

## Fork 后配置发布

若要基于 Fork 仓库独立构建并发布自己的客户端与服务端镜像：

1. 在 Fork 仓库启用 GitHub Actions，并将 [`.github/workflows/release.yml`](.github/workflows/release.yml) 与 [`.github/workflows/manual-build.yml`](.github/workflows/manual-build.yml) 中的 `IMAGE_NAME` 改为你自己的 Docker Hub 仓库（例如 `your-user/nora-music`）。
2. 为自己的应用生成长期妥善保存的 **Android release keystore** 与 **Ed25519 更新签名密钥对**（切勿复用上游密钥，也不要提交进 Git）。
3. 在仓库的 **Settings → Secrets and variables → Actions** 中配置以下凭据：

**Repository secrets：**

| Secret | 用途 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Android release keystore 文件的 Base64 内容 |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore 密码 |
| `ANDROID_KEY_ALIAS` | 签名密钥别名 |
| `ANDROID_KEY_PASSWORD` | 该别名的私钥密码 |
| `UPDATE_SIGNING_PRIVATE_KEY` | Ed25519 更新签名私钥的 Base64 内容 |
| `DOCKERHUB_USERNAME` | Docker Hub 用户名 |
| `DOCKERHUB_TOKEN` | 具备推送权限的 Docker Hub Token |

**Repository variables**（注意是 Variables 而非 Secrets）：

| Variable | 必填 | 用途 |
| --- | --- | --- |
| `NORA_UPDATE_PUBLIC_KEY` | 是 | 与 `UPDATE_SIGNING_PRIVATE_KEY` 配对的 Ed25519 公钥 Base64 |
| `NORA_MIN_SUPPORTED_VERSION` | 否 | 最低支持版本号，默认 `0.1.0` |
| `NORA_SHIPHUB_URL` | 否 | ShipHub 更新服务 HTTPS 地址 |
| `NORA_SHIPHUB_APP_ID` | 否 | ShipHub 应用标识，默认 `noramusic` |

> [!IMPORTANT]
> 同一套 Android 证书用于保持后续版本覆盖安装能力；更换更新公钥会导致旧版客户端拒绝验证新更新包。如需与上游客户端在同一设备共存，请同时调整 Android `applicationId` 与原生包名。

---

## 构建 APK 与镜像

- **手动测试构建**：在 Actions 中运行 **Manual build → Run workflow**，选择可信分支并输入高于 `mobile/pubspec.yaml` 的版本号 `X.Y.Z`（不带 `v`）。构建通过 Flutter 静态分析后，会在 Artifacts 产出 `armeabi-v7a` / `arm64-v8a` 分包 APK 与更新清单（保留 14 天），并推送 `dev-X.Y.Z-<run_id>-<attempt>` 测试镜像，不覆盖 `latest`。
- **正式发布**：在 GitHub Releases 创建并发布 `vX.Y.Z` Release。流水线会自动执行静态分析、构建并签名双架构 APK、生成 ShipHub `.apk.sig` 签名与 `SHA256SUMS.txt` 上传至 Release，同时推送 Docker Hub 的 `X.Y.Z` 与 `latest` 标签。

> [!WARNING]
> 手动构建同样会使用正式签名凭据，请仅在可信分支触发，并仅将测试镜像部署到独立的测试服务与数据卷。

---

## NoraMusic 生态

- **[NoraMusic-Desktop](https://github.com/NoraMusic/NoraMusic-Desktop)**：Electron + React 桌面端客户端（macOS / Windows）。
- **[NoraMusic-Plugins](https://github.com/NoraMusic/NoraMusic-Plugins)**：桌面端曲库插件、音乐源插件、SDK 与发布工具。
- **[NoraMusic-Theme](https://github.com/NoraMusic/NoraMusic-Theme)**：`.noratheme` 主题开发套件、官方主题包与独立主题商店服务。
- **[NoraMusic-Prototype](https://github.com/NoraMusic/NoraMusic-Prototype)**：桌面端高保真交互原型与前端开发标注规范。

参与本仓库开发前，请先阅读 [AGENTS.md](AGENTS.md)。

---

## 致谢与参考

- 本项目在产品与设计理念上参考了 [澜音（CeruMusic）](https://github.com/timeshiftsauce/CeruMusic)，特此致谢。
