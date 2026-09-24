# NoraMusic 项目骨架设计

## 1. 文档目的和阶段划分

本文档描述仓库当前结构、已落地的 Android 行为原型，以及后续生产版客户端、后端和部署层的目标骨架。

当前仓库已经存在并持续维护一个 Android 原型：

```text
android-prototype/
```

它是唯一的 Android 原型，用于指导后续安卓开发的页面结构、交互逻辑、状态契约和数据流转。不得再创建第二个 Android 原型目录。

生产版客户端预留在 `mobile/`，但目前尚未创建。`prototype/` 只保存早期 HTML/视觉参考资料，不承载 Android 行为逻辑，也不作为正式业务代码。

## 2. 当前仓库结构

```text
NoraMusic/
├── README.md
├── android-prototype/              # 已存在，唯一 Android 行为原型
│   ├── android/                    # Flutter 生成的 Android 工程
│   ├── assets/                     # 原型图片和本地资源
│   ├── lib/
│   │   ├── core/
│   │   ├── data/
│   │   ├── screens/
│   │   ├── state/
│   │   ├── theme/
│   │   └── widgets/
│   ├── test/
│   ├── pubspec.yaml
│   └── README.md
├── prototype/                      # 早期 HTML/视觉参考
├── docs/                           # 技术和骨架文档
├── mobile/                         # 预留，未来生产版 Flutter Android 工程
├── backend/                        # 预留，未来 Go API 服务
├── contracts/                      # 预留，OpenAPI 等共享契约
└── infra/                          # 预留，部署和备份配置
```

## 3. 顶层目录职责

### `android-prototype/`

唯一的 Android 行为原型，负责：

- 页面结构和页面间导航。
- 搜索、歌手、专辑、歌单、榜单等详情参数传递。
- 播放队列、播放模式和当前歌曲状态。
- 收藏、保存歌单/专辑、个人歌单和下载任务演示。
- 一起听房间创建、加入、设置和最近房间演示。
- Android 返回键和嵌套路由行为。

原型使用本地内存状态，不包含生产后端、真实音频引擎或跨设备同步。

### `prototype/`

保存早期 HTML/视觉参考资料。它可以帮助确认视觉方向，但不应继续作为 Android 交互逻辑的修改入口。

### `mobile/`

未来的生产版 Flutter Android 工程。创建时：

- 只启用 Android 平台，不生成 `ios/`。
- applicationId 和 namespace 使用 `top.mynora.noramusic`。
- 不把 `android-prototype` 复制成第二份原型。
- 不把 HTML 原型直接迁移成 WebView。
- 不把原型 Mock 数据直接作为正式数据层。

### `backend/`

未来的 Go 自托管 API 服务，负责：

- 账号和认证集成。
- 音源统一适配。
- 搜索、歌单、专辑、歌词和播放地址接口。
- 云歌单和备份同步。
- 一起听房间和实时事件。
- 分享链接。
- AI 服务代理能力。
- 脱敏诊断接口。

### `contracts/`

保存客户端和后端共享的接口契约。未来的 `contracts/openapi/noramusic.yaml` 是 REST API 的唯一描述来源，客户端和服务端都根据它生成或校验接口模型。

### `infra/`

保存部署设计和环境说明。未来包含 Docker Compose、Caddy、备份策略和数据卷说明。

## 4. Android 原型骨架

### 4.1 原型目录

```text
android-prototype/
├── android/
├── assets/
├── lib/
│   ├── core/
│   │   └── router.dart
│   ├── data/
│   │   ├── mock_data.dart
│   │   ├── models.dart
│   │   └── real_data.dart
│   ├── main.dart
│   ├── screens/
│   │   ├── account/
│   │   ├── discover/
│   │   ├── library/
│   │   ├── main/
│   │   ├── player/
│   │   ├── settings/
│   │   ├── sheets/
│   │   ├── together/
│   │   └── registry.dart
│   ├── state/
│   │   └── app_state.dart
│   ├── theme/
│   │   └── tokens.dart
│   └── widgets/
├── test/
│   ├── core/router_test.dart
│   ├── screens/prototype_flows_test.dart
│   └── state/app_state_test.dart
├── pubspec.yaml
└── README.md
```

### 4.2 原型模块职责

#### `lib/core/`

保存不属于具体业务页面的基础能力。当前主要是 `AppRouter`：

- 维护路由栈。
- 为每个路由保存 `arguments`。
- 支持 `go`、`goTab`、`back`。
- 保证同一路由的不同详情参数可以共存。

#### `lib/data/`

保存原型模型和样本数据：

- `models.dart`：`Song`、`PlaybackContext`、`Playlist`、`AlbumInfo`、`RoomSession` 等。
- `mock_data.dart`：样本歌曲、歌单、专辑、歌手、房间和查询辅助函数。
- `real_data.dart`：当前原型需要展示的真实封面或本地资源映射。

歌曲 ID 统一使用：

```text
source:remoteId
```

#### `lib/state/`

`AppState` 是原型的共享状态入口，负责：

- 当前播放上下文和计时进度。
- 队列新增、插队、删除和清空。
- 播放模式和手动切歌。
- 收藏、保存歌单/专辑、关注歌手。
- 个人歌单编辑。
- 下载任务演示。
- 房间创建、加入、设置、退出和最近记录。
- 主题、环境动效、字号等全局偏好。

页面不得为同一业务状态创建第二份长期副本。

#### `lib/screens/`

按用户可见功能分组：

```text
account/    登录、资料、云服务器、云同步
discover/   搜索、歌手、专辑、歌单和榜单
library/    收藏、个人歌单、本地音乐、最近播放、下载
main/       发现、音乐库、一起听、我的等主 Tab
player/     播放器、歌词、音效、输出设备和驾驶模式
settings/   设置、音源、存储、权限、分享和系统能力入口
sheets/     歌曲操作和通用底部面板
together/   创建、加入、最近房间、房间页和房间设置
```

#### `lib/theme/`

保存颜色、间距、字号、圆角、背景和动效令牌。页面优先使用主题令牌，不在业务页面重复定义视觉常量。

#### `lib/widgets/`

保存跨页面复用的外壳、封面、图标、弹层、提示和通用控件。

### 4.3 原型数据流

```text
用户操作
  ↓
Screen / Sheet
  ↓
AppState 或 AppRouter
  ↓
统一模型和本地状态
  ↓
notifyListeners()
  ↓
相关页面重新读取同一份状态
```

原型不使用数据库和网络请求模拟持久化。演示状态仅在当前进程内有效，重启后恢复为初始样本。

### 4.4 原型必须保持的契约

- `PlaybackContext` 是播放来源、队列、当前索引和播放模式的单一来源。
- 播放全部必须建立当前列表的播放上下文，不能只播放第一首后回到全局队列。
- 顺序、随机、单曲循环和列表循环必须在自动结束时使用各自语义；手动下一首优先级单独处理。
- 公开推荐歌单和个人歌单必须是不同集合；个人歌单的新增、编辑、删除不能修改公开样本。
- 歌手、专辑、歌单、榜单和个人歌单详情必须通过路由参数传递选中对象或稳定 ID。
- 收藏、加入歌单、队列编辑和下载任务创建必须实际更新共享状态；仅显示 Toast 的占位操作要明确标记。
- 创建、加入、最近房间和房间设置必须围绕同一个 `RoomSession` 流转名称、口令、类型和权限。
- 根页面返回交给 Android 系统；房间页退出前需要确认。

## 5. 生产版 Flutter 客户端骨架

未来创建 `mobile/` 后，目标结构如下：

```text
mobile/
├── android/
│   └── app/
│       └── src/
│           └── main/
│               ├── AndroidManifest.xml
│               └── kotlin/
│                   └── top/
│                       └── mynora/
│                           └── noramusic/
├── lib/
│   ├── app/
│   ├── core/
│   ├── features/
│   │   ├── discover/
│   │   ├── player/
│   │   ├── library/
│   │   ├── together/
│   │   ├── account/
│   │   ├── settings/
│   │   └── system/
│   ├── infrastructure/
│   │   ├── audio/
│   │   ├── android/
│   │   ├── network/
│   │   └── storage/
│   └── generated/
├── test/
├── integration_test/
├── pubspec.yaml
└── README.md
```

### `lib/app/`

负责：

- App 根组件。
- Material 3 主题。
- 深色/浅色主题。
- 生产路由表和深链。
- 全局 Provider。
- 错误边界。
- 应用生命周期监听。

### `lib/core/`

保存跨模块且不属于具体业务的内容：

```text
core/
  constants/
  errors/
  result/
  logging/
  routing/
  theme/
  extensions/
  widgets/
```

`core/` 不应依赖具体业务模块。

### `lib/features/discover/`

对应原型中的发现、搜索、歌单详情、歌手、专辑和榜单。

依赖：

- `SourceProvider`
- `CatalogRepository`
- `PlaybackController`

### `lib/features/player/`

对应正在播放、播放队列、歌词、音质、音效和输出设备。

核心接口：

```text
AudioEngine
LyricsController
QueueController
AudioEffectsController
```

该模块不能直接依赖其他 Feature 的页面实现。

### `lib/features/library/`

对应收藏、自建歌单、本地音乐、最近播放、下载管理和导入歌单。

核心接口：

```text
LibraryRepository
PlaylistRepository
LocalMusicRepository
DownloadManager
```

### `lib/features/together/`

对应创建房间、加入房间、房间主页、房间设置和最近房间。

核心接口：

```text
RoomGateway
RoomPlaybackController
RoomChatController
```

### `lib/features/account/`

对应登录、个人资料、云服务器、云歌单和云歌单详情。

核心接口：

```text
AuthRepository
ServerConnectionRepository
CloudPlaylistRepository
```

### `lib/features/settings/`

对应设置、设置搜索、导航与交互、音源管理、备份恢复、LX 同步、悬浮歌词、蓝牙歌词、存储与缓存和目录监听。

设置模块只保存偏好和配置，不直接操作 Android 系统 API。

### `lib/features/system/`

对应维护与诊断、权限与后台运行、分享、分享海报、听歌识曲、AI 助手、AI 设置、AI 能力边界和 DLNA 投屏。

系统能力通过 `AndroidBridge`、`AiProvider`、`RecognitionProvider` 和 `CastController` 接口访问。

## 6. 生产版基础设施骨架

### `lib/infrastructure/audio/`

包含：

- `just_audio` 封装。
- `audio_service` `AudioHandler`。
- `audio_session` 配置。
- 播放队列。
- 播放 URL 解析。
- 播放状态转换。

页面只通过 `AudioEngine` 读取或修改播放状态。

### `lib/infrastructure/android/`

包含 Android 原生能力的 Dart 侧适配：

- SAF。
- 悬浮窗。
- 音效。
- 下载任务。
- 麦克风采集。
- 蓝牙歌词。
- DLNA 网络发现辅助。

未来生产 Kotlin 实现位于：

```text
mobile/android/app/src/main/kotlin/top/mynora/noramusic/
```

当前原型的 Kotlin 入口位于：

```text
android-prototype/android/app/src/main/kotlin/com/noramusic/noramusic/
```

两个路径属于不同阶段，不能混用。

### `lib/infrastructure/network/`

包含：

- Dio 配置。
- Token 拦截器。
- OpenAPI Client。
- WebSocket Client。
- 重试和断线恢复。
- 网络错误映射。

该目录不保存业务状态。

### `lib/infrastructure/storage/`

包含：

- Drift 数据库。
- 数据库迁移。
- DAO。
- 本地文件路径。
- 安全存储。
- 备份导入导出。

### `lib/generated/`

只保存生成文件：

- OpenAPI Client。
- Drift 生成代码。
- Riverpod Provider 生成代码。
- JSON/Freezed 生成代码。

禁止手工修改生成文件。

## 7. 后端模块骨架

```text
backend/
├── cmd/
│   └── api/
├── internal/
│   ├── auth/
│   ├── source/
│   ├── catalog/
│   ├── playlist/
│   ├── library/
│   ├── download/
│   ├── room/
│   ├── share/
│   ├── ai/
│   └── diagnostics/
├── migrations/
└── tests/
```

### `backend/cmd/api/`

保存 API 服务启动入口，只负责组装配置、依赖和路由。

### `backend/internal/auth/`

负责 Logto/OIDC 集成、Token 验证、用户身份映射和权限检查。

### `backend/internal/source/`

负责 `SourceProvider` 接口、协议适配器、搜索结果转换、播放地址解析、歌词、封面和源站错误转换。

### `backend/internal/catalog/`

负责歌曲、歌手、专辑和榜单的统一查询模型。

### `backend/internal/playlist/`

负责云歌单、平台歌单导入和歌单差异更新。

### `backend/internal/library/`

负责收藏、最近播放和用户音乐库同步。

### `backend/internal/download/`

负责下载任务元数据、任务状态和服务端下载能力预留。手机本地下载的实际文件任务仍由 Android 客户端执行。

### `backend/internal/room/`

负责一起听房间生命周期、成员和角色、共享队列、审批、播放状态、WebSocket 事件以及 revision 冲突控制。

### `backend/internal/share/`

负责分享链接、有效期、撤回和访问权限。

### `backend/internal/ai/`

负责 OpenAI 兼容服务商配置、流式响应和服务端代理预留。

### `backend/internal/diagnostics/`

负责健康检查、脱敏日志和客户端诊断信息。

## 8. 依赖方向

正式实现时固定以下依赖方向：

```text
Feature Presentation
  ↓
Feature Controller / ViewModel
  ↓
Feature Use Case
  ↓
Repository / Gateway Interface
  ↓
Infrastructure Implementation
```

约束：

- 页面不能直接调用 Dio。
- 页面不能直接访问 Drift DAO。
- 页面不能直接调用 MethodChannel。
- Domain 模型不能依赖 Flutter Widget。
- Infrastructure 可以实现 Domain 接口，但 Domain 不反向依赖 Infrastructure。
- Feature 之间通过公共接口或全局服务交互，不直接访问对方内部实现。

原型阶段的 `Screen -> AppState/AppRouter -> 本地数据` 是上述生产分层的行为验证版，不要求把 `AppState` 原样搬进生产工程。

## 9. 核心接口位置

接口定义放在相应 Feature 的 `domain` 或 `application` 层，具体实现放在 `infrastructure`：

| 接口 | 所属能力 | 主要实现 |
| --- | --- | --- |
| `AudioEngine` | 播放器 | just_audio + audio_service |
| `SourceProvider` | 音源 | 后端统一 API |
| `LibraryRepository` | 音乐库 | Drift + API |
| `DownloadManager` | 下载 | Kotlin WorkManager |
| `RoomGateway` | 一起听 | REST + WebSocket |
| `AiProvider` | AI 助手 | OpenAI 兼容 API |
| `AndroidBridge` | Android 系统能力 | Kotlin Platform Channel |
| `RecognitionProvider` | 听歌识曲 | 录音桥接 + 服务端 |
| `CastController` | DLNA 投屏 | 局域网发现 + DLNA 控制 |

## 10. 原型到生产版的迁移边界

| 能力 | 当前原型 | 生产版替换方向 |
| --- | --- | --- |
| 播放状态 | `AppState` + `PlaybackContext` | Riverpod + `AudioEngine` |
| 歌曲数据 | `mock_data.dart` / `real_data.dart` | Repository + Source API |
| 歌曲身份 | `source:remoteId` | 保持同一规则，写入数据库 |
| 路由 | `AppRouter` + 参数对象 | `go_router` + 深链 |
| 收藏/歌单 | 内存集合 | Drift + API 同步 |
| 房间 | `RoomSession` 本地演示 | REST 快照 + WebSocket 事件 |
| 下载 | `DownloadTask` 演示 | 持久化任务 + WorkManager |
| 播放引擎 | 计时器 | just_audio + audio_service |
| 原生能力 | 页面级演示入口 | Kotlin Bridge 和生命周期服务 |

迁移时先锁定行为契约，再替换数据和基础设施实现。不能因为更换技术层就重新定义同一按钮的语义。

## 11. 推荐实施顺序

1. 继续以 `android-prototype/` 作为唯一交互验收基线。
2. 从原型测试中提取播放、歌曲身份、歌单隔离、路由参数和房间状态契约。
3. 创建 `mobile/`、`backend/`、`contracts/` 的生产边界。
4. 确定 OpenAPI、领域模型和数据库表。
5. 首先完成播放器、发现、搜索和音乐库闭环。
6. 接入 SAF、本地扫描、下载和后台播放。
7. 实现账号、云歌单、分享和备份。
8. 最后实现一起听、AI、识曲、蓝牙歌词和 DLNA。

所有页面路由可以在早期建立，但功能按垂直切片推进。

## 12. 当前阶段边界

已存在：

- `android-prototype/` Flutter Android 原型。
- 原型页面、共享状态、路由参数和测试。
- `docs/` 技术选型和项目骨架文档。

尚未创建：

- `mobile/` 生产版 Flutter 工程。
- `backend/` Go 服务实现。
- `contracts/openapi/noramusic.yaml` 实际接口文件。
- SQL 迁移文件。
- Docker Compose 和 Caddy 配置。
- 生产签名和发布配置。

当前文档更新不改变原型代码，也不把尚未实现的生产能力描述为已完成。
