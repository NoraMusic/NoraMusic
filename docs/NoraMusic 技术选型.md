# NoraMusic 技术选型

> 本文档是技术选型摘要。完整的模型、状态、路由、数据库、接口、测试和任务设计以 [详细开发设计文档](详细开发设计文档/README.md) 为准；本文不再单独维护另一套技术基线。

> 已确认：客户端内置平台目录 + 用户导入 LX 音源，无需部署 NoraMusic 后端或登录即可浏览、搜索；有可用音源后可真实播放。Go 仅提供可选云功能。优先级为 P0 全部页面、P1 无云基础听歌、P2 增强和云端。

## 1. 文档目的和当前状态

本文档同时描述两件事：

1. 已落地的 Android 行为原型，用于约束页面交互、状态变化和数据流转。
2. 后续生产版 Android 客户端、后端和系统能力的技术规划。

当前仓库中只有一个 Android 原型：

```text
prototype/android-prototype/
```

它是后续安卓开发的唯一行为和交互参考。`prototype/html-prototype/` 目录中的内容仅作为早期 HTML/视觉参考，不是 Android 原型，也不是正式业务代码。未来的生产客户端预留在 `mobile/`，目前尚未创建。

当前已存在的 `prototype/android-prototype` 是 Flutter 工程，使用本地内存数据完成页面和交互演示；它不是生产客户端，不代表后端、真实音频播放、数据库、跨设备同步或账号体系已经实现。

## 2. 已确认约束

| 项目 | 当前原型 | 生产版规划 |
| --- | --- | --- |
| 客户端平台 | Android | Android |
| UI 技术 | Flutter + Dart | Flutter + Dart |
| iOS | 不创建 | 不创建 |
| 原型工程 | `prototype/android-prototype/` | 不再新增第二个 Android 原型 |
| 原型包名 | `com.noramusic.noramusic` | `top.mynora.noramusic` |
| 原型数据 | 本地内存 Mock/样本数据 | 客户端平台适配器 + 本地数据库；云数据单独接入 |
| 原型播放 | 计时演示 | `just_audio` + `audio_service` |
| 后端 | 未接入 | 可选自托管 Go 云服务，不提供音乐目录/解析 |
| 部署 | 未创建 | Docker Compose，目标为 VPS/NAS |
| 数据策略 | 进程内状态 | 本地优先，云端能力可选 |

### 2.1 默认假设

- 产品正式名称使用 NoraMusic，NovaMusic 视为早期原型名称。
- 原型中的样本数据只用于验证交互，不作为生产数据源。
- 音源服务的可用性、接口权限和授权范围需要在接入前单独确认。
- 后端不直接托管或分发未获得授权的音频内容。
- 生产依赖版本在实际开发时选择当前稳定版本，并提交依赖锁文件。
- 暂不锁定云厂商，服务应能在普通 Linux VPS 或 NAS 上运行。

## 3. 当前 Android 原型的技术基线

### 3.1 当前数据流

```text
页面 Widget
  ↓
AppRouter + AppState(ChangeNotifier)
  ↓
mock_data.dart / real_data.dart
  ↓
本地内存状态和样本数据
```

原型不引入生产级 Repository、数据库或网络层。所有会影响交互验证的状态集中在 `AppState`，页面通过共享状态读写，避免各页面维护互相矛盾的副本。

### 3.2 已落地的核心模型

当前模型位于 `prototype/android-prototype/lib/data/models.dart`：

| 模型 | 作用 |
| --- | --- |
| `Song` | 歌曲标题、艺人、专辑、时长、来源和封面 |
| `PlaybackContext` | 当前播放来源、歌曲 ID 列表、当前索引和播放模式 |
| `Playlist` | 公开歌单、个人歌单和保存的歌单 |
| `PlaylistTarget` | 歌单/榜单详情页的路由参数 |
| `AlbumInfo` | 专辑详情页的路由参数 |
| `RoomSession` | 一起听房间的名称、口令、类型、权限和成员摘要 |
| `DownloadTask` | 下载演示任务及状态 |

歌曲业务主键统一为：

```text
source:remoteId
```

例如 `kw:r001` 和 `wy:r001` 是两个不同的歌曲。播放队列、收藏、下载任务和个人歌单只保存这个统一主键。

### 3.3 已落地的状态契约

- `PlaybackContext` 是播放队列、当前索引、播放来源和播放模式的单一来源。
- “播放全部”会以当前歌单、专辑或榜单的歌曲建立播放上下文。
- 详情页点歌保留当前详情页作为播放来源；播放队列弹层点歌不替换已有上下文。
- 顺序播放在队尾停止；随机播放避免多首歌曲时立即重复当前歌曲；单曲循环只影响自动结束；列表循环在队尾回到第一首。
- 显式的“下一首播放”优先于随机或单曲循环，执行一次后恢复用户选择的模式。
- 公开推荐歌单、个人自建歌单、收藏的歌单/专辑分别存储，个人歌单的编辑和删除不影响公开样本。
- 路由栈为页面保存参数，歌手、专辑、歌单、榜单和个人歌单详情返回时恢复原对象或 ID。
- 创建、加入、最近房间和房间设置共享 `RoomSession`；房间退出、解散和最近记录有明确的本地状态变化。
- 系统返回键优先回退嵌套路由；房间页先确认退出；根页面交给 Android 系统退出。

这些契约是后续生产实现必须保持的行为基线。生产版可以替换存储和服务实现，但不能在没有产品决策的情况下改变这些交互语义。

### 3.4 当前演示边界

已实现为本地交互的能力：

- 发现、搜索、歌手、专辑、歌单和榜单页面之间的参数传递。
- 播放上下文、队列编辑、播放模式、进度演示和当前歌曲状态。
- 收藏、保存歌单/专辑、个人歌单编辑、下载任务演示。
- 一起听房间的创建、加入、最近房间、权限设置和本地房间状态。
- Android 返回键和嵌套路由返回。

仍是演示或规划状态的能力：

- 没有真实音频流和后台播放服务。
- 下载任务不获取真实文件。
- 状态不持久化，进程重启后恢复为样本初始状态。
- 没有真实账号、云同步、多人连接、口令时效和服务端房间。
- 平台导入/更新、AI、听歌识曲、悬浮歌词、蓝牙歌词和 DLNA 等入口按页面提示保留为演示或开发中能力。

### 3.5 原型验证命令

在 `prototype/android-prototype/` 目录执行：

```sh
flutter test
flutter analyze --no-fatal-infos
flutter build apk --debug
```

当前测试覆盖播放状态机、歌曲身份、公开/个人歌单隔离、搜索空结果、详情参数恢复、房间创建/加入/设置、手机宽度交互和 Android 返回键。

## 4. 生产版总体架构

生产版采用可独立听歌的 Android Flutter 客户端、可选自托管云服务和 Android 原生桥接：

```text
Flutter UI
  ↓
Feature Controller / ViewModel
  ↓
Domain Use Case
  ↓
Repository / Gateway 接口
  ├── Drift + SQLite
  ├── MusicCatalogRepository -> Dart/Dio 平台目录
  ├── TrackResolver -> 本地资产 / 用户 LX 音源
  ├── 可选 CloudApiClient（云功能白名单）
  ├── just_audio + audio_service
  └── Kotlin Android Bridge

LxRuntimeGateway -> Pigeon -> Android IPC -> :lx_runtime QuickJS 工作线程

Flutter Cloud Features（未配置不连接）
  ↓ REST / WebSocket，保留 baseUri 的路径前缀
可选 Go API Service -> SQLite (WAL)
```

正式页面不直接访问数据库、HTTP 客户端、播放器实例或 Android API。播放器、下载、SAF、悬浮歌词等能力通过应用服务或 Gateway 暴露给功能模块。

## 5. Flutter 生产版选型

### 5.1 UI 和导航

- Flutter stable channel
- Dart 3
- Material 3
- `ThemeExtension` 保存颜色、间距、圆角、阴影、字体和动效令牌
- 自定义深色/浅色主题，保持原型的蓝色和青色视觉方向
- `go_router` 管理路由、返回栈、页面参数和深链
- `lucide_icons_flutter` 提供线性图标

不使用 Cupertino 组件作为主要 UI 体系，也不为 iOS 兼容引入额外布局分支。

### 5.2 状态和依赖注入

- `flutter_riverpod`：状态管理和依赖注入
- `riverpod_generator`：生成 Provider
- `freezed`：不可变状态、联合状态和 `copyWith`
- `json_serializable`：请求和响应模型序列化

页面状态统一拆分为：

```text
Initial
Loading
Content
Empty
Error
PermissionRequired / NeedsLogin / Unavailable
Submitting / Success
```

原型中的“规划中”“待联调”“阻塞”状态，在正式客户端中转换为明确的能力状态，不继续使用静态演示逻辑。

参考：<https://docs.flutter.dev/app-architecture/guide>

### 5.3 网络和 API 契约

- `Dio`：平台、脚本、云、AI/识曲及媒体下载独立客户端，只有云客户端注入 NoraMusic Token
- OpenAPI 3：仅可选云 REST 契约；平台目录使用客户端 adapter DTO
- 生成 Dart API Client，生成代码放在 `lib/generated/`
- WebSocket：一起听房间的实时通信
- `connectivity_plus`：网络状态提示和离线策略

客户端不在业务代码中拼接 URL，不在页面中处理 JSON Map。

### 5.4 本地数据

- Drift + SQLite
- 使用数据库迁移管理版本变化
- 使用 Drift Stream 驱动本地列表和计数更新
- 为歌曲、歌手、专辑、歌单和歌词建立必要索引
- 为本地搜索预留 SQLite FTS5 设计

本地数据库是以下功能的第一数据源：

- 音乐库
- 收藏
- 自建歌单
- 最近播放
- 下载任务
- 音源配置
- 播放偏好
- 音效预设

### 5.5 密钥和敏感配置

- `flutter_secure_storage` 保存登录 Token、服务器凭据和 AI API Key。
- API Key 不写入普通数据库、不写入日志、不进入备份文件。
- 日志统一脱敏，禁止记录完整 URL、Token、Cookie 和 API Key。

## 6. 音频、后台和 Android 原生能力

### 6.1 播放器

选择：

- `just_audio`：音频加载、播放、队列、循环、倍速和进度
- `audio_service`：后台播放、媒体通知、锁屏按钮、耳机按键和 MediaSession
- `audio_session`：音频焦点、电话中断、导航播报和音频会话配置

应用只维护一个全局播放引擎。页面通过 Notifier/UseCase 调用 `PlaybackController`，不直接持有播放器实例。

Android 侧使用统一的 `PlaybackService` / `AudioHandler`：

- 播放队列由 PlaybackController 管理，AudioHandler 只适配系统命令和同一份快照。
- 当前歌曲、播放状态和进度向 Riverpod 暴露 Stream。
- 迷你播放器、全屏播放器和锁屏通知使用同一份状态。
- 播放 URL 过期时由 `TrackResolver` 通过本地音源重新解析，不经过 Go。

参考：

- <https://pub.dev/packages/just_audio>
- <https://pub.dev/packages/audio_service>
- <https://developer.android.com/media/media3/session/background-playback>

### 6.2 Android 原生桥接

使用 Kotlin 编写 Android 专属实现，通过 Pigeon 或受控 Platform Channel 暴露接口。

| 能力 | 选择 | 原因 |
| --- | --- | --- |
| LX 脚本运行时 | QuickJS 专用服务进程 + 工作线程 + watchdog | P1 解析必须，不把超时等同于终止 JS |
| SAF 目录授权 | Kotlin `DocumentFile` + 持久化 URI 权限 | 需要长期访问目录和递归扫描 |
| 目录监听 | Kotlin 文件观察服务 | Android 文件系统监听不适合仅靠页面轮询 |
| EQ 和音效 | Android `AudioEffect` | 需要系统音频效果链 |
| 下载 | Kotlin WorkManager / 前台任务 | 支持重试、恢复、进度和进程重启 |
| 悬浮歌词 | Kotlin Overlay Service | 需要 `SYSTEM_ALERT_WINDOW` 特殊权限 |
| 听歌识曲 | Kotlin `AudioRecord` | 需要稳定的麦克风采集和生命周期管理 |
| 蓝牙歌词 | Kotlin Bluetooth/AVRCP 适配 | 车机协议和设备差异较大 |
| DLNA | Dart 控制协议 + Kotlin 网络发现辅助 | 需要局域网设备发现和 Multicast Lock |

原生桥接只处理运行时、系统能力、生命周期和硬件交互，不承载产品业务规则。Pigeon 不自动生成服务进程/线程调度；IPC 和进程回收由 Kotlin 宿主实现，见详细设计 `13`。

### 6.3 SAF、存储和下载

- 音乐目录使用 SAF 授权，不申请全盘存储权限。
- 用户授权的 URI 保存到 `local_roots`。
- 扫描结果写入本地数据库。
- 下载文件默认保存到应用专属目录。
- 用户选择外部下载目录时再次使用 SAF。
- 下载任务持久化，支持暂停、恢复、重试、取消和断点续传。
- 下载进度通过事件或数据库状态传回 Flutter。

`file_picker` 可用于备份文件选择；音乐目录仍使用原生 SAF 层，以满足持久化授权和目录监听需求。

参考：<https://pub.dev/packages/file_picker>

## 7. 生产版领域模型

原型模型与生产模型的对应关系：

| 原型模型 | 生产版方向 |
| --- | --- |
| `Song` | `Track`，补充来源、流媒体版本和同步字段 |
| `PlaybackContext` | 播放会话/队列状态，继续保持单一来源 |
| `Playlist` | `Playlist` + `PlaylistEntry` |
| `RoomSession` | 本地房间视图 + 服务端房间快照 |
| `DownloadTask` | 本地持久化任务和 WorkManager 任务 |

公共模型摘要（以详细设计 `05` 为准，不另建同义模型）：

```text
Track
Artist
Album
SourceRecord / SourceScriptId / SourceCapability
ProviderPayload / PlayableResource
LyricsDocument
Playlist
PlaylistEntry
QueueEntry / PlaybackContext / PlaybackSnapshot
Favorite
HistoryEvent
LocalRoot
DownloadTask
ServerConfig / AccountSession
AiConfig
AppError / FeatureAvailability
```

本地数据表以详细设计 `06` 为唯一 schema，摘要：

```text
tracks
artists
albums
source_records
source_logs
cache_entries
playlists
playlist_entries
queue_entries
favorites
playback_history
playback_daily_stats
local_roots
local_media
download_tasks
download_assets
account_sessions
backup_records
room_cache
app_logs
```

生产版必须保留来源限定的歌曲身份，不允许恢复为只有平台内短 ID 的数据结构。

平台代码不是脚本主键。一份脚本支持多个平台，source_records 以 UUID 为主键并记录版本/hash/能力/运行状态；URL 缓存按歌曲、音质、脚本 ID 和版本/hash 隔离。脚本源码和第三方凭据不上传云端。

### 7.1 备份和恢复

- 文件格式：`nova-backup.json`
- 必须携带格式版本。
- 导出歌单、收藏、播放偏好和应用设置。
- 不包含音频文件。
- 导入前校验版本和必要字段。
- 使用事务导入，失败自动回滚。

## 8. 后端技术选型

### 8.1 服务端

选择：

- Go 当前稳定版本
- `chi` HTTP 路由
- SQLite + WAL 持久化业务数据
- Go migration/DAO 层管理 schema 和事务
- OpenAPI 3 维护 REST 接口契约
- 标准 WebSocket 提供一起听实时事件
- 账号首版使用服务端 Session/Token 抽象，具体身份提供商不作为客户端基线

Go 服务按领域拆分，不按页面拆分：

```text
auth
account
playlists
sync
backups
rooms
shares
updates
diagnostics
```

### 8.2 自托管部署

```text
Nginx（支持 /noramusic/ 挂载）
  ↓
Go API
  └── SQLite (WAL)
```

部署目标：

- Linux VPS
- 家用 NAS
- 单机 Docker Compose

Nginx 负责 HTTPS 和反向代理。SQLite 文件仅 Go 访问。允许云地址 `https://xx.zha.top/noramusic`，规范化后 REST/WS/分享/更新均保留前缀。配置、PUBLIC_BASE_URL、Upgrade 头、心跳及根域/子路径验收见 [详细设计 15](详细开发设计文档/15-账号、云歌单、分享与备份.md)。

### 8.3 客户端音乐适配（不属于后端）

客户端定义 MusicCatalogRepository 与 TrackResolver 两类接口：

```text
MusicCatalogRepository -> Dart 平台 adapter -> 搜索/推荐/详情/歌词/封面
TrackResolver -> 本地文件/下载/音频缓存 -> 用户 LX 音源 -> PlayableResource
```

页面只依赖统一模型；平台请求/分页/字段转换由客户端 adapter 封装。P1 kw 目录和最小脚本能力，P2 更多平台和源管理。未导入音源仍能搜索，在线播放需可用源；完全断网只能使用缓存目录和实际文件。详见 [10](详细开发设计文档/10-P1搜索与基础播放设计.md)、[13](详细开发设计文档/13-音源、搜索扩展与平台适配.md)。

## 9. 一起听实时通信

REST 用于房间查询和持久化操作，WebSocket 用于实时事件：

```text
POST /api/v1/rooms
POST /api/v1/rooms/join
GET  /api/v1/rooms/{roomId}
WS   /api/v1/rooms/{roomId}/ws
```

房间播放状态包含：

```text
version
roomItemId / SongKey / SharedTrackSnapshot
positionMs
serverTime
playing
queue
updatedBy
```

客户端连接后先获取完整快照，再接收增量事件。操作携带 version、operationId，服务端拒绝过期写入。上述为内部路径，外部加挂载前缀。房间只同步快照和指令，不共享音频 URL/脚本/密钥，每台设备自行解析。

断线策略：

- WebSocket 断开后指数退避重连。
- 重连时携带最后收到的事件序号。
- 服务端返回缺失事件或新的完整快照。
- 聊天消息失败后明确提示。
- 播放状态和共享队列以服务端状态为准。

## 10. AI、识曲、歌词和投屏

### 10.1 AI 助手

- 定义 `AiProvider` 接口。
- 默认支持 OpenAI 兼容协议。
- 支持 DeepSeek、硅基流动和自定义服务商配置。
- API Key 默认保存在本机安全存储。
- 客户端直连用户配置的第三方服务，不经过 NoraMusic 代理。
- 支持流式回复。
- AI 只返回建议和解释。
- 播放、收藏、建歌单等实际操作必须由用户确认。

### 10.2 听歌识曲

```text
麦克风权限
  ↓
AudioRecord 采样
  ↓
客户端直连用户配置的第三方识曲服务
  ↓
Track 匹配结果
  ↓
搜索、播放或收藏
```

识曲供应商暂不锁定，抽象 RecognitionRepository。未配服务仅本功能不可用，不能用参考项目不可用占位实现证明真实识曲。

### 10.3 歌词

- 在线歌词由客户端平台 adapter / LyricsRepository 提供，不经过 Go。
- 本地歌词从音频同目录扫描。
- LRC 解析在客户端完成。
- 歌词时间轴统一转换成毫秒。
- 悬浮歌词、播放器歌词和蓝牙歌词共用同一份歌词状态。

### 10.4 DLNA

- 使用局域网设备发现和 DLNA 控制协议。
- 播放、暂停、音量和进度由投屏控制器统一管理。
- 设备发现失败时提供手动重试。
- 首批只保证常见电视和音箱设备。
- 车机蓝牙歌词和 DLNA 均需要真实设备验收。

## 11. 原型功能到技术模块的映射

| 原型分组 | 当前原型位置 | 生产版技术模块 |
| --- | --- | --- |
| 发现 | `lib/screens/discover/`、`lib/screens/main/discover_screen.dart` | `discover`、`catalog`、`source` |
| 播放 | `lib/screens/player/`、`AppState` | `player`、`audio`、Android Bridge |
| 音乐库 | `lib/screens/library/` | `library`、Drift、SAF、WorkManager |
| 一起听 | `lib/screens/together/` | `together`、REST、WebSocket |
| 账号 | `lib/screens/account/` | `account`、Session/Token、SQLite |
| 设置 | `lib/screens/settings/` | `settings`、`system`、原生桥接 |
| 系统能力 | 设置入口及相关 sheets | `system`、`share`、`ai`、`cast` |

当前原型的共享基础设施：

```text
prototype/android-prototype/lib/core/
prototype/android-prototype/lib/data/
prototype/android-prototype/lib/state/
prototype/android-prototype/lib/theme/
prototype/android-prototype/lib/widgets/
```

## 12. 风险和规避

| 风险 | 处理方式 |
| --- | --- |
| 原型和生产数据结构分叉 | 保留 `source:remoteId`，生产迁移时建立显式映射 |
| 原型播放语义被生产播放器覆盖 | 以 `PlaybackContext` 契约和状态机测试为验收基线 |
| 音源协议变更 | 客户端目录/脚本分离，页面依赖统一领域接口 |
| 音源授权和可用性 | 首先确认接口授权、使用范围和缓存限制 |
| Android 厂商后台限制 | 前台服务、通知、电池优化引导和设备矩阵 |
| SAF 目录权限差异 | 原生 Kotlin 统一封装并持久化 URI |
| 下载进程被杀 | WorkManager、任务持久化和恢复 |
| EQ 在不同设备表现不同 | Android 原生效果链，按设备验证 |
| 一起听状态冲突 | 服务端 version、operationId 和快照恢复 |
| DLNA 设备兼容性 | 先支持常见设备，保留设备适配层 |
| AI API Key 泄漏 | 本机安全存储、日志脱敏、独立客户端及 origin 校验，不建云代理 |

## 13. 分阶段实施顺序

### 阶段 0：Android 行为原型，已完成

- 建立唯一的 `prototype/android-prototype/` Flutter 工程。
- 完成主要页面、路由参数和本地交互。
- 统一歌曲身份、播放上下文、歌单隔离和房间会话。
- 增加单元测试和 Widget 流程测试。
- 保留真实后端、音频和系统能力的演示边界。

### P0：生产工程及全部页面

- 创建 `mobile/` Android-only Flutter 工程。
- 固定生产包名 `top.mynora.noramusic`。
- 建立领域模型、分层、路由和数据库约定。
- 完成详细设计 `09` 全部页面、状态和导航，不只先做播放器/发现；真实能力未接入不得假成功。

### P1：客户端基础听歌

- 无云/无账号的 kw 发现、歌单和搜索分页。
- 统一平台策略/注册表、single-flight、平台及 host 请求调度、30 分钟到 1 小时随机非音频缓存。
- LX 文件导入、激活、QuickJS/Pigeon/服务进程、watchdog 和音频解析。
- just_audio/audio_service、完整队列/模式、MiniPlayer、系统通知和后台播放。
- 无源/失效源/平台故障/完全离线状态分别验收。

### P2：本地音乐和系统增强

- SAF 目录授权。
- 本地音乐扫描。
- 下载任务。
- 用户主动下载后的完整音频缓存提升、独立元数据补全、默认关闭的跨平台自动切源。
- 后台下载恢复及设备能力增强（基础后台播放已在 P1）。
- 缓存和音效。

### P2：可选账号和云端

- Session/Token 登录。
- 云歌单。
- 备份恢复。
- 分享链接。
- 服务器配置。

### P2：实时和扩展能力

- 一起听房间、共享队列、审批和聊天。
- AI 助手。
- 听歌识曲。
- 悬浮歌词。
- 蓝牙歌词。
- DLNA 投屏。

## 14. 暂不锁定的决策

以下内容在开始对应模块前再确认：

- 平台端点实际可用性和接口授权方式；P1 kw 目录 + 用户 LX 音源方案已锁定，不再改为 Go。
- 识曲服务供应商。
- DLNA 设备兼容范围。
- 蓝牙歌词支持的车机协议。
- AI/识曲第三方 provider 的协议范围（客户端直连已确定，不增加 NoraMusic 后端代理）。
- 是否需要对象存储服务。
- 是否需要多实例 API 部署。
- 是否需要公开注册和社交账号登录。

## 15. 文档验收标准

- 文档明确 `prototype/android-prototype/` 是唯一 Android 原型。
- 文档不再声称当前没有 Flutter 工程或实现代码。
- 文档区分原型包名 `com.noramusic.noramusic` 和生产规划包名 `top.mynora.noramusic`。
- 文档明确原型、本地状态、生产客户端、后端和部署层的边界。
- 文档中的原型路径与仓库实际目录一致。
- 文档明确播放、歌曲身份、歌单隔离、路由参数和房间会话契约。
- 文档保留所有尚未锁定的生产技术决策，避免把规划误写成已实现能力。

## 16. 本轮缓存和来源策略补充

客户端目录使用策略模式：

```text
MusicCatalogRepository
  -> PlatformCacheRepository（新鲜命中/合并刷新）
  -> MusicPlatformRegistry
  -> MusicPlatformStrategy(kw/kg/tx/wy/mg)
  -> PlatformRequestScheduler
  -> Dart/Dio platform endpoint
```

P1 只启用 `kw`，但从第一天使用统一策略接口，后续增加咪咕、网易等平台不修改页面和 UseCase。每个平台自己声明页码起点、offset/cursor、固定页大小和 hasMore 规则；不能把 kw 的零基页码套给其它平台。跨平台匹配由独立 `TrackMatchingService` 负责，不在每个平台复制匹配算法。

搜索、推荐、歌单曲目、详情、歌词、封面和匹配结果使用 30 分钟到 1 小时随机缓存期限，在 200/304 成功时生成并持久化 `fetchedAt/lastValidatedAt/expiresAt/ETag/Last-Modified`。读取缓存和失败不能续期；304 不重复下载 body。平台目录、详情补查、封面、歌词、匹配和 LX 可归属 HTTP 统一经过调度器，默认每平台最多 2 个在途、启动间隔至少 1 秒、滚动 60 秒最多 30 次、全局外部 HTTP 最多 4 个，媒体传输最多 2 个。请求取消、总 deadline、single-flight 和 429 冷却是实现硬约束。

音频缓存与用户下载是两个独立命名空间。播放、预加载、缓存完成和缓存扫描不创建下载任务；只有用户明确点击单曲或批量下载，才允许查询同音质、同资源版本且完整性为 `complete` 的音频缓存，完成传输证据、字节覆盖、大小/checksum、容器和音轨验证后再移动/复制到下载目录。元数据补全失败不重新下载音频。

自动换源默认关闭，普通歌曲先尝试原平台；详情失效、无地址、平台请求失败、超时、限流和音频加载失败时，按 `kw -> kg -> tx -> wy -> mg` 严格校验标题、艺人和时长，只使用当前激活脚本可解析且目录支持搜索的平台。每个平台搜索前 8 项、最多尝试一个无歧义候选，搜索、解析与首次加载共用 32 秒预算；不自动启用其他脚本，不绕过请求冷却，用户取消不触发换源。汽水只导入原始信息，在播放、下载和投屏时强制使用按需匹配，不修改全局开关；成功映射独立持久化，原始 SongKey 与实际资源身份分离。

“失败继续下一首”独立持久化且默认关闭：自动换源关闭时原平台失败即按队列顺序继续，开启时等可用平台全部失败后再继续；只有列表循环允许回绕，连续失败链中每首最多尝试一次。暂停、停止、手动切歌和用户取消不会自动推进队列，一起听不允许客户端自行换歌。本地文件不替换为网络版本；下载换源前清除残留文件，磁盘、标签和投屏设备控制失败不触发换源，下载与投屏失败不推进本机队列。
