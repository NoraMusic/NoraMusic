# NoraMusic 项目骨架设计

> 本文档是仓库骨架摘要。完整的工程目录、分层规则、领域模型、数据库、状态、路由、测试和任务执行方式以 [详细开发设计文档](详细开发设计文档/README.md) 为准。

> 云端可选：目录和音频解析全部在客户端完成。P0 全部页面 -> P1 kw 目录及用户 LX 音源真实听歌 -> P2 增强和云端；不以创建 backend 或配置账号作为 P1 前置。

## 1. 文档目的和阶段划分

本文档描述仓库当前结构、已落地的 Android 行为原型，以及后续生产版客户端、后端和部署层的目标骨架。

当前仓库已经存在并持续维护一个 Android 原型：

```text
prototype/android-prototype/
```

它是唯一的 Android 原型，用于指导后续安卓开发的页面结构、交互逻辑、状态契约和数据流转。不得再创建第二个 Android 原型目录。

生产版客户端预留在 `mobile/`，但目前尚未创建。`prototype/html-prototype/` 保存早期 HTML/视觉参考资料，不承载 Android 行为逻辑，也不作为正式业务代码。

## 2. 当前仓库结构

```text
NoraMusic/
├── README.md
├── prototype/
│   ├── android-prototype/          # 已存在，唯一 Android 行为原型
│   └── html-prototype/             # 早期 HTML/视觉参考
├── docs/                           # 技术和骨架文档
├── mobile/                         # 预留，未来生产版 Flutter Android 工程
├── backend/                        # 预留，P2 可选 Go 云服务
├── contracts/                      # 预留，OpenAPI 等共享契约
└── infra/                          # 预留，部署和备份配置
```

## 3. 顶层目录职责

### `prototype/android-prototype/`

唯一的 Android 行为原型，负责：

- 页面结构和页面间导航。
- 搜索、歌手、专辑、歌单、榜单等详情参数传递。
- 播放队列、播放模式和当前歌曲状态。
- 收藏、保存歌单/专辑、个人歌单和下载任务演示。
- 一起听房间创建、加入、设置和最近房间演示。
- Android 返回键和嵌套路由行为。

原型使用本地内存状态，不包含生产后端、真实音频引擎或跨设备同步。

### `prototype/html-prototype/`

保存早期 HTML/视觉参考资料。它可以帮助确认视觉方向，但不应继续作为 Android 交互逻辑的修改入口。

### `mobile/`

未来的生产版 Flutter Android 工程。创建时：

- 只启用 Android 平台，不生成 `ios/`。
- applicationId 和 namespace 使用 `top.mynora.noramusic`。
- 不把 `prototype/android-prototype` 复制成第二份原型。
- 不把 HTML 原型直接迁移成 WebView。
- 不把原型 Mock 数据直接作为正式数据层。

### `backend/`

未来的可选 Go + SQLite(WAL) 自托管云服务，仅负责：

- 账号注册、登录、退出。
- 云歌单、云同步和冲突处理。
- 分享链接创建和读取。
- 云备份上传、下载和管理。
- 一起听房间、聊天、共享队列和标准 WebSocket。
- 远程更新检查和服务端诊断。

不创建音乐目录/搜索/歌词/音频解析或 AI/识曲代理模块。客户端本地备份、下载和诊断不需服务端。

### `contracts/`

保存可选云的共享接口契约。未来 `contracts/openapi/noramusic.yaml` 描述云 REST API；音乐平台 DTO 和 LX 协议在客户端维护，不放入 Go 云音乐 API。

### `infra/`

保存部署设计、Nginx 子路径配置、PUBLIC_BASE_URL、备份和 SQLite 数据卷说明。`https://xx.zha.top/noramusic` 的 REST/WS/分享/更新使用统一保前缀规则，见详细设计 `15`。首版不以 PostgreSQL、Redis 为前置依赖。

## 4. Android 原型骨架

### 4.1 原型目录

```text
prototype/android-prototype/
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
│   ├── routing/
│   ├── designsystem/
│   ├── domain/
│   │   ├── models/
│   │   ├── repositories/
│   │   ├── services/
│   │   └── usecases/
│   ├── data/
│   │   ├── catalog/adapters/kw/
│   │   ├── database/
│   │   ├── repositories/
│   │   └── api/
│   ├── features/
│   │   ├── discover/
│   │   ├── search/
│   │   ├── player/
│   │   ├── lyrics/
│   │   ├── library/
│   │   ├── local_music/
│   │   ├── downloads/
│   │   ├── history/
│   │   ├── together/
│   │   ├── account/
│   │   ├── settings/
│   │   ├── assistant/
│   │   ├── recognition/
│   │   ├── share/
│   │   └── cast/
│   ├── infrastructure/
│   │   ├── player/
│   │   ├── lx/
│   │   ├── native/
│   │   ├── network/
│   │   ├── downloads/
│   │   └── websocket/
│   └── generated/
├── test/
├── integration_test/
├── pigeons/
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
  cancellation/
  ids/
  time/
  permissions/
  extensions/
```

`core/` 不应依赖具体业务模块。

### `lib/features/discover/`

对应原型中的发现、搜索、歌单详情、歌手、专辑和榜单。

依赖：

- `MusicCatalogRepository`（客户端目录，不依赖 activeSource）
- `PlaybackController`

### `lib/features/player/`

对应正在播放、播放队列、歌词、音质、音效和输出设备。

核心接口：

```text
PlaybackController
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

### 系统和智能功能

对应维护与诊断、权限与后台运行、分享、分享海报、听歌识曲、AI 助手、AI 设置、AI 能力边界和 DLNA 投屏。

分散到 `settings`、`assistant`、`recognition`、`share`、`cast`，不再新建万能 system feature。通过 Native Gateway、AiRepository、RecognitionRepository 和 CastController 访问；第三方 AI/识曲直连，只有远端更新/诊断依赖云。

## 6. 生产版基础设施骨架

### `lib/infrastructure/player/`

包含：

- `just_audio` 封装。
- `audio_service` `AudioHandler`。
- `audio_session` 配置。
- 播放队列。
- 使用 TrackResolver 返回的资源，解析编排不放 Widget。
- 播放状态转换。

页面通过 Notifier/UseCase 调用全局 PlaybackController，系统 AudioHandler 也走同一命令入口。

### `lib/infrastructure/native/` 与 `lib/infrastructure/lx/`

包含 Android 原生能力的 Dart 侧适配：

- SAF。
- 悬浮窗。
- 音效。
- 下载任务。
- 麦克风采集。
- 蓝牙歌词。
- DLNA 网络发现辅助。
- LX 类型化网关及专用运行进程、HTTP/工具桥、watchdog。具体契约见详细设计 `13`。

未来生产 Kotlin 实现位于：

```text
mobile/android/app/src/main/kotlin/top/mynora/noramusic/
```

当前原型的 Kotlin 入口位于：

```text
prototype/android-prototype/android/app/src/main/kotlin/com/noramusic/noramusic/
```

两个路径属于不同阶段，不能混用。

### `lib/infrastructure/network/`

包含：

- 隔离的平台/脚本/云/第三方/媒体 HTTP 配置。
- 仅云客户端 Token 拦截器与保前缀 endpoint builder。
- 可选云 OpenAPI Client。
- WebSocket Client。
- 重试和断线恢复。
- 网络错误映射。

该目录不保存业务状态。

### `lib/data/database/` 和本地 Repository

包含：

- Drift 数据库。
- 数据库迁移。
- DAO。
- 本地文件/安全存储放 infrastructure/native；备份编排放 Repository。

### `lib/generated/`

OpenAPI 客户端等独立生成产物可放这里；其它生成文件遵守工具要求（如 Dart part 文件与源文件同目录），不为了统一目录破坏生成器约定：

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
│   ├── account/
│   ├── playlists/
│   ├── sync/
│   ├── backups/
│   ├── rooms/
│   ├── shares/
│   ├── updates/
│   └── diagnostics/
├── migrations/
└── tests/
```

### `backend/cmd/api/`

保存 API 服务启动入口，只负责组装配置、依赖和路由。

### `backend/internal/auth/`

负责 Session/Token 验证、用户身份映射和权限检查；具体第三方身份提供商可在账号模块实施前单独决定。

### `backend/internal/account/`

负责云账户资料；退出/删除云配置不删除客户端本地歌曲和脚本。

### `backend/internal/playlists/`

负责用户云歌单及版本，不代查平台歌单。仅存歌曲身份和安全快照，不存音频 URL。

### `backend/internal/sync/`

负责操作幂等、增量游标和冲突检测。云歌单与本地库映射按服务器/账号隔离。

### `backend/internal/backups/`

负责云备份文件上传/下载/版本/校验；本地文件导出导入由客户端完成。

### `backend/internal/rooms/`

负责房间、成员、共享队列、审批、控制和 WebSocket，以及 version/operationId 冲突控制；不解析音乐，每设备自行解析。

### `backend/internal/shares/`

负责分享快照、链接、有效期、撤回和访问权限；公开 URL 由 PUBLIC_BASE_URL 构建。

### `backend/internal/updates/`

负责可信更新元数据和更新资源；资源 URL 同样保留部署前缀。

### `backend/internal/diagnostics/`

负责最小 health 和授权后的服务端诊断。不自动接收客户端日志；本地诊断完全独立。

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

共享接口固定在 `lib/domain/repositories` 或 `services`；功能编排在 UseCase，数据实现放 data，平台设施放 infrastructure，与详细设计 `03` 一致：

| 接口 | 所属能力 | 主要实现 |
| --- | --- | --- |
| `PlaybackController` | 播放器 | just_audio + audio_service |
| `MusicCatalogRepository` | 目录 | 客户端 Dart/Dio 平台 adapter + 缓存 |
| `SourceRepository` / `LxRuntimeGateway` | 脚本 | 私有文件/Drift + Kotlin QuickJS 服务 |
| `TrackResolver` | 音频解析 | 有效本地文件/下载/缓存，或客户端 LX musicUrl |
| `LibraryRepository` | 音乐库 | 本地 Drift；可选云同步另接 |
| `DownloadManager` | 下载 | Flutter 调度器 + Android 后台任务桥接 |
| `RoomGateway` | 一起听 | REST + WebSocket |
| `AiProvider` | AI 助手 | OpenAI 兼容 API |
| `AndroidBridge` | Android 系统能力 | Kotlin Platform Channel |
| `RecognitionRepository` | 听歌识曲 | 录音桥接 + 用户配置第三方直连 |
| `CastController` | DLNA 投屏 | 局域网发现 + DLNA 控制 |

## 10. 原型到生产版的迁移边界

| 能力 | 当前原型 | 生产版替换方向 |
| --- | --- | --- |
| 播放状态 | `AppState` + `PlaybackContext` | Riverpod + PlaybackController |
| 歌曲数据 | `mock_data.dart` / `real_data.dart` | 客户端 Catalog Repository + providerPayload |
| 歌曲身份 | `source:remoteId` | 保持同一规则，写入数据库 |
| 路由 | `AppRouter` + 参数对象 | `go_router` + 深链 |
| 收藏/歌单 | 内存集合 | Drift + 可选云同步，不需账号即可本地使用 |
| 房间 | `RoomSession` 本地演示 | REST 快照 + WebSocket 事件 |
| 下载 | `DownloadTask` 演示 | 持久化任务 + WorkManager |
| 播放引擎 | 计时器 | just_audio + audio_service |
| 原生能力 | 页面级演示入口 | Kotlin Bridge 和生命周期服务 |

迁移时先锁定行为契约，再替换数据和基础设施实现。不能因为更换技术层就重新定义同一按钮的语义。

## 11. 推荐实施顺序

1. 继续以 `prototype/android-prototype/` 作为唯一交互验收基线。
2. 从原型测试中提取播放、歌曲身份、歌单隔离、路由参数和房间状态契约。
3. P0 创建 mobile 工程、设计系统、领域模型/状态和路由；先完成全部页面。
4. P0 全页参数、状态、返回、输入/弹层验收，不假成功。
5. P1 接 kw 目录、LX 最小导入/激活/运行时/解析、真实播放器及后台控制，无云无账号验收。
6. P2 接 SAF、本地扫描、下载、歌词和多平台增强。
7. P2 按需建立 backend/contracts/infra，实现账号、云歌单/同步、在线分享、云备份。
8. P2 一起听依赖可选云；AI/识曲直连第三方、DLNA 用局域网，彼此不强制前置。

全部页面必须在 P0 优先完成，功能按可验收纵向切片推进；详细任务卡以 `20` 为准。

## 12. 当前阶段边界

已存在：

- `prototype/android-prototype/` Flutter Android 原型。
- 原型页面、共享状态、路由参数和测试。
- `docs/` 技术选型和项目骨架文档。

尚未创建：

- `mobile/` 生产版 Flutter 工程。
- `backend/` Go 服务实现。
- `contracts/openapi/noramusic.yaml` 实际接口文件。
- SQL 迁移文件。
- Docker Compose 和 Nginx 生产配置（详细设计已有子路径示例，不代表已经部署）。
- 生产签名和发布配置。

当前文档更新不改变原型代码，也不把尚未实现的生产能力描述为已完成。

## 13. 平台策略、缓存和下载骨架补充

生产客户端的目录和资源相关文件按以下方式组织：

```text
mobile/lib/
├── domain/services/
│   ├── music_platform_strategy.dart
│   ├── music_platform_registry.dart
│   ├── track_matching_service.dart
│   ├── platform_request_scheduler.dart
│   └── platform_cache_repository.dart
├── data/catalog/adapters/
│   ├── kw/
│   ├── kg/
│   ├── tx/
│   ├── wy/
│   └── mg/
└── infrastructure/downloads/
    ├── audio_cache_store.dart
    ├── cache_integrity_verifier_impl.dart
    ├── download_manager.dart
    ├── download_transfer_journal.dart
    ├── metadata_enricher.dart
    └── file_transfer_executor.dart
```

`MusicCatalogRepository` 是页面唯一入口，注册表选择平台策略。策略负责平台请求、分页、字段映射和能力声明；缓存 Repository 负责 30 分钟到 1 小时随机非音频缓存、条件请求和 single-flight；调度器负责每平台并发 2、启动间隔 1 秒、滚动 60 秒 30 次、全局外部 HTTP 4 和媒体 2 的保守限制。页面不能直接调用平台 Dio。

P1 先完成策略、分页、调度和目录缓存；P2 再落地音频完整性、缓存提升、元数据和跨平台匹配。Android 主进程 `network/RequestBudgetHost.kt` 是唯一预算所有者，Dart 经 `pigeons/request_budget_api.dart` 调用，LX/媒体也共用；just_audio 原生媒体入口的接入门禁见详细设计 `13.13.3`，不能仅靠 Dio 拦截器宣称全面限流。

`audio_cache_store` 和 `download_manager` 必须分开。播放/预加载产生的完整音频缓存不会自动出现在下载列表；只有用户点击下载，且缓存具备传输完成证据、完整字节覆盖、大小/checksum 和容器音轨验证，才允许通过 transfer journal 移动或复制为下载资产。失败、崩溃、SAF、空间不足和播放占用都必须保留可恢复阶段。

自动切源由 `TrackMatchingService` 和 `SourceSwitchCoordinator` 提供，默认关闭，普通播放、用户下载和投屏共用持久化设置。普通歌曲优先原平台；资源缺失、详情失效、请求失败、超时、限流及媒体加载失败后，按 `kw -> kg -> tx -> wy -> mg` 搜索其他可用平台，每个平台最多尝试一个严格标题/艺人/时长匹配的候选。每个平台搜索、解析和首次加载共用 32 秒预算，取消会终止在途请求；不绕过请求调度和冷却，不自动启用或切换音源脚本。

汽水歌单仅导入原始元数据，播放、下载和投屏时强制启用上述匹配策略，不改写全局开关。成功匹配关系独立持久化，播放 URL 仍使用短缓存；实际来源记录在资源和下载任务中，原始歌曲身份、收藏、歌单和听歌记录不被改写。旧汽水导入条目保留原 Key 并补全导入来源，不臆造已丢失的汽水 ID。

“失败继续下一首”默认关闭，独立于自动换源，仅作用于本机播放队列：启用换源时等待可用平台全部失败，否则原平台失败后直接按队列顺序前进；只有列表循环允许回绕，连续失败最多遍历一轮，实际播放进度推进后重置失败集合。取消、暂停、停止和手动切歌不触发跳歌；一起听不允许客户端擅自换源或推进房间队列。本地文件不会自动替换为在线资源。
