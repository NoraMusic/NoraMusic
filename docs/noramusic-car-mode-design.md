# NoraMusic 车机兼容设计方案（Apple CarPlay & Android Auto）

> 关联交互原型：[docs/prototypes/car-mode-prototype.html](prototypes/car-mode-prototype.html)（浏览器直接打开可交互体验 CarPlay / Android Auto 双端 4 Tab 流程）

---

## 1. 背景与现状

### 1.1 当前能力
- **系统「播放中」(Now Playing) 已打通**：`mobile/lib/features/player/application/audio_playback_service.dart` 已通过 `audio_service` 对接 iOS `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` 与 Android `MediaSession`，因此连接 CarPlay 或车载蓝牙后，车机原生「播放中」界面已可正常显示歌名、歌手、封面、进度条及上一首/暂停/下一首控制。
- **iOS 引擎底座已就绪**：
  - `mobile/ios/Runner/AppDelegate.swift` 已采用 `allowHeadlessExecution: true` 的共享单例 `FlutterEngine`（`playbackEngine()`）。
  - `mobile/ios/Runner/SceneDelegate.swift` 已复用该单例引擎。
  - `mobile/ios/Runner/NoraPlaybackShortcuts.swift` 已实现原生等待 Dart 引擎 ready 的通道模式（`noramusic/playback_requests`）及 `ResumeNoraMusicIntent` 快捷指令。
  - 以上结构使 CarPlay 可在手机锁屏或 App 未打开时直接无头拉起同一套播放引擎，无需重构主架构。
- **Android 媒体服务底座已就绪**：
  - `mobile/android/app/src/main/AndroidManifest.xml` 已注册 `com.ryanheise.audioservice.AudioService`（包含 `android.media.browse.MediaBrowserService`）与 `CarBluetoothReceiver`。

### 1.2 当前缺失
- **车机桌面无独立 App 入口**：连接 CarPlay / Android Auto 后桌面不显示 NoraMusic 图标，无法直接在车机屏幕上选歌、切换歌单、播放收藏或查看队列。
- **缺少面向驾驶场景的媒体浏览树**：`NoraAudioHandler` 尚未实现 `getChildren`、`playFromMediaId`、`search`、`playFromSearch` 等车载浏览与语音点播能力。

---

## 2. 签名与分发约束（重要）

针对个人与朋友自用场景（无付费 Apple Developer 账号，iOS 通过 MacBook Xcode 免费 Personal Team 每 7 天重签一次）：

| 平台 | 分发/签名现状 | 车机实车表现 | 工程处理方式 |
| --- | --- | --- | --- |
| **Android Auto** | 侧载 APK，无商店审批门槛 | 在手机「Android Auto 开发者设置」勾选**未知来源**后，**实车直接显示完整图标与界面** | 完整接入，实车直接可用 |
| **Apple CarPlay** | 免费 Personal Team **不支持** `com.apple.developer.carplay-audio` Entitlement | ① 实车（非越狱普通 iPhone）桌面不会出现 App 图标，仅保留系统「播放中」；<br>② **Xcode CarPlay Simulator** 可 100% 完整运行调试 | ① 完整实现 `CarPlaySceneDelegate`；<br>② 把 `com.apple.developer.carplay-audio` 隔离到独立编译配置/xcconfig 开关，保证 7 天免费签名默认正常编译装机不报错，未来有付费证书或支持自定义 entitlement 环境时一键开启；<br>③ 同步增强现有「播放中」远程控制与 Siri 快捷指令自动续播 |

---

## 3. 车机信息架构与驾驶快速操作规范

车机端不照搬手机 App 的 Tab 结构，而是以**“视线离开路面 ≤ 1.5 秒、高频动作 1 键出声、最大层级 ≤ 2 层”**为目标重新设计。

### 3.1 4 大顶层 Tab（CarPlay 与 Android Auto 1:1 统一）

| Tab | 媒体树节点 ID | 核心定位 | 交互内容 |
| --- | --- | --- | --- |
| **1. 速播** | `car://quick` | 上车 1 秒出声 | 顶部 4 个大块一键动作：**一键续播**、**我喜欢 · 随机播**、**最近播放 · 连播**、**离线安全歌单**；下方横向展示最近常听的 4 个歌单封面（CarPlay `CPListImageRowItem` / AA Grid） |
| **2. 歌单** | `car://playlists` | 听自己攒的歌 | 「我喜欢的音乐」置顶在第一行，下面扁平列出自建歌单、云歌单、收藏歌单（不再套二级分类文件夹）；点击进入歌曲列表，顶部提供「播放全部」「随机播放」 |
| **3. 最近** | `car://recent` | 找回刚听的歌 / 看队列 | 顶部置顶「当前播放队列（N 首）」入口，下方直接列出最近播放单曲，点击立即切歌 |
| **4. 离线** | `car://offline` | 地库/高速无网救场 | 顶部「随机播放全部离线歌曲」大按钮，下方合并展示「本地导入 + 已下载 + 已缓存」曲目，无网环境零失败 |

### 3.2 「播放中」(Now Playing) 定制
- **基础控制**：大号上一首 / 播放暂停 / 下一首、封面、歌名、歌手、进度条。
- **驾驶高频扩展动作**：
  - `♥ 喜欢 / 取消喜欢`
  - `🔁 播放模式切换`（顺序 / 随机 / 单曲循环）
  - `📋 接下来播放`（CarPlay `CPNowPlayingTemplate.shared.isUpNextButtonEnabled = true`；Android Auto 队列按钮）

### 3.3 驾驶安全红线
- **不放键盘搜索 Tab**：行驶中禁用软键盘；Android Auto 通过系统语音走 `search` / `playFromSearch`，CarPlay 通过 Siri 快捷指令触发。
- **触控区与对比度**：大行高（≥ 60pt）、大字号、深色防眩光高对比度。
- **弱网/断网静默容错**：行驶经过隧道或地库断网时，点播在线曲目或切歌失败自动静默跳过至下一首离线/已缓存曲目，不弹出阻塞提示。

---

## 4. 统一架构：Dart `CarMediaBrowseService`

新增平台无关的业务层服务 `CarMediaBrowseService`（严格遵守 UI/原生不直连数据库与播放器的仓库边界，仅通过 Riverpod / Repository / `PlaybackService` 访问数据）：

```text
Apple CarPlay (CarPlaySceneDelegate.swift) ── MethodChannel / Pigeon ──┐
                                                                       ├──▶ CarMediaBrowseService (Dart)
Android Auto (NoraAudioHandler / MediaBrowserService) ─────────────────┘        ├── Library / Favorites / Playlists
                                                                                ├── ListeningHistory / OfflineLibrary
                                                                                └── PlaybackService / QueueController
```

### 4.1 统一节点协议
- `car://root` → 返回 4 个顶层 Tab 节点
- `car://quick` → 返回 4 个快捷播放动作 + 常听歌单行
- `car://quick/action/{resume|fav_shuffle|recent_play|offline_play}` → 直接执行起播动作
- `car://playlists` → 返回「我喜欢」+ 自建/云/收藏歌单列表
- `car://playlists/{playlistId}` → 返回歌单快捷操作（顺序/随机）+ 曲目列表
- `car://recent` → 返回「当前队列」入口 + 最近播放曲目
- `car://queue` → 返回当前播放队列曲目列表
- `car://offline` → 返回「全部离线随机播」入口 + 本地/已下载/已缓存曲目列表

### 4.2 封面与防盗链适配
- 现有在线曲目封面可能需要自定义请求头（如 `user-agent`），车机系统直接拉取远程 URL 容易出现空白图或超时。
- 统一在 Dart/本地缓存层提供小尺寸缩略图文件（如 160×160）：
  - **iOS CarPlay**：读取本地缩略图文件转 `UIImage` 传给 `CPListItem` / `CPListImageRowItem`。
  - **Android Auto**：通过现有 `FileProvider` 暴露 `content://` URI 并授予 `FLAG_GRANT_READ_URI_PERMISSION`。

---

## 5. 实施任务清单（TODO）

### Phase 1：Dart 统一车机媒体浏览层（双端共用）
- [ ] 在 `mobile/lib/features/player/application/`（或 `features/car/`）新增 `CarMediaBrowseService` 与精简 DTO（`CarMediaNode`、`CarMediaAction`）。
- [ ] 实现 4 大 Tab 数据聚合：
  - `car://quick`（最近续播状态、我喜欢随机、最近连播、离线兜底 + 常听 4 歌单）
  - `car://playlists` 与 `car://playlists/{id}`
  - `car://recent` 与 `car://queue`
  - `car://offline`（合并本地音乐、已下载、自动缓存）
- [ ] 实现起播与控制方法：`playNode(nodeId)`、`toggleFavoriteCurrent()`、`cyclePlayMode()`、`searchAndPlay(query)`。
- [ ] 实现弱网/断网静默跳过逻辑：无网环境下遇到未缓存曲目自动跳至下一首可用离线曲目。
- [ ] 封面缩略图本地缓存辅助，确保车机列表加载快、不白图、不爆内存。

### Phase 2：Android Auto 兼容（实车立即可用）
- [ ] 新增 `mobile/android/app/src/main/res/xml/automotive_app_desc.xml`（声明 `<uses name="media" />`）。
- [ ] 更新 `mobile/android/app/src/main/AndroidManifest.xml`，在 `<application>` 内注册 `com.google.android.gms.car.application`。
- [ ] 配置 `FileProvider` 封面缓存路径，支持车机读取本地封面 `content://` URI。
- [ ] 在 `NoraAudioHandler` 中重写 `getChildren`、`playFromMediaId`、`search`、`playFromSearch` 并委托给 `CarMediaBrowseService`。
- [ ] 为根节点与子列表附加 `CONTENT_STYLE_BROWSABLE_HINT` / `CONTENT_STYLE_PLAYABLE_HINT`（Grid / List 样式提示）。
- [ ] 补全 `PlaybackState` 自定义动作（喜欢/取消喜欢、切换播放模式），使其在 Android Auto「播放中」界面可一键点击。
- [ ] 补全/完善 `CarBluetoothReceiver` 车载蓝牙自动续播逻辑（可由设置项控制开关）。

### Phase 3：Apple CarPlay 兼容（含免费签名隔离）
- [ ] 拆分 iOS Entitlements 配置：
  - 默认 `Runner.entitlements` 保持兼容 7 天免费 Personal Team 签名（不含 `com.apple.developer.carplay-audio`）。
  - 新增 `RunnerCarPlay.entitlements`（含 `com.apple.developer.carplay-audio = true`）及对应 Xcode Build Configuration / xcconfig 开关，用于 CarPlay Simulator 调试及未来付费证书/支持自定义 entitlement 环境一键开启。
- [ ] 更新 `mobile/ios/Runner/Info.plist`：
  - `UIApplicationSupportsMultipleScenes` 设为 `true`。
  - 在 `UISceneConfigurations` 中增加 `CPTemplateApplicationSceneSessionRoleApplication` → `CarPlaySceneDelegate`。
- [ ] 新增 `mobile/ios/Runner/CarPlaySceneDelegate.swift` 与原生通道桥接（复用 `AppDelegate.playbackEngine()` 无头引擎）：
  - 构建 4 Tab `CPTabBarTemplate`（速播 / 歌单 / 最近 / 离线）。
  - 支持 `CPListTemplate`、`CPListImageRowItem`、歌单二级钻取及点击播放后自动推送 `CPNowPlayingTemplate.shared`。
  - 配置 `CPNowPlayingTemplate.shared`：开启 `isUpNextButtonEnabled = true`（点击弹出队列 `CPListTemplate`），并添加「喜欢」「播放模式」自定义按钮。
  - 监听 Dart 播放状态流，实时同步列表正在播放指示器与喜欢图标状态。
- [ ] 增强 `NoraPlaybackShortcuts.swift` 与设置页引导：补充「连接 CarPlay 时自动续播」iOS 快捷指令配置指引，提升当前 7 天免费签名真机的实车体验。

### Phase 4：通用车载体验增强（可选）
- [ ] 车载蓝牙歌词（AVRCP Metadata）设置开关：按歌词时间轴节流推送当前歌词行到媒体标题/歌手栏（检测 CarPlay 连接时默认可关闭，避免覆盖歌名）。
- [ ] 在设置页增加「车载模式」分组（车载自动续播开关、车载蓝牙歌词开关、CarPlay 快捷指令引导、Android Auto 未知来源开启说明）。

---

## 6. 验证清单

- [ ] **静态检查**：在 `mobile/` 执行 `flutter analyze --no-fatal-warnings --no-fatal-infos` 零错误。
- [ ] **Dart 单元测试**：覆盖 `CarMediaBrowseService` 的 4 个 Tab 节点生成、歌单钻取、无网跳过未缓存曲目、收藏/模式状态同步。
- [ ] **Android Auto 验证**：
  - 使用 Android Auto Desktop Head Unit (DHU) 模拟器或实车（开启开发者设置 → 未知来源）验证：桌面图标出现、4 个 Tab 展示、封面加载、切歌、喜欢/模式自定义按钮、队列、语音搜歌。
- [ ] **Apple CarPlay 验证**：
  - 默认免费签名配置：确认 Xcode 7 天 Personal Team 真机编译安装无 entitlement 报错。
  - CarPlay 开关配置：在 Xcode CarPlay Simulator 验证冷启动无头拉起、4 个 Tab 切换、1 键速播、歌单二级页、Now Playing 扩展按钮与「接下来播放」队列。
