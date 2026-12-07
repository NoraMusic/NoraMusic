# NoraMusic 桌面端技术架构

调研于 2026 年 12 月 6 日。

建议在现有 `mobile/` Flutter 工程增加 `macos/` 和 `windows/` 两个原生入口。四个平台共用 Riverpod 业务状态、音乐目录、曲目解析规则、曲库和云同步。桌面端共用一套窗口界面，系统媒体控制、窗口生命周期和文件授权由各自的原生适配层处理。桌面首发直接连接现有 Go 服务的账号和同步 API，音乐搜索、解析和实际播放继续在客户端完成。[Flutter 桌面支持][flutter-desktop] · [现有客户端架构](../README.md#客户端架构) · [Go API 路由](../backend/internal/server/server.go#L92)

首轮建议以 **Apple Silicon Mac 和 Windows 11 x64** 为验收目标。最低 macOS 版本在锁定插件、Xcode 和实际安装验证后确定。Intel Mac、Windows ARM64 按实机验收结果分别扩大覆盖范围。以当前 CI 固定的 Flutter `3.47.5` 和仓库依赖锁为调研基线。[现有发布工作流](../.github/workflows/release.yml#L97) · [Flutter 平台支持范围][flutter-platforms]

```mermaid
flowchart TD
    Mobile["Android / iOS 页面"] --> App["共享 Riverpod 应用服务<br/>播放、曲库、搜索、同步"]
    Desktop["macOS / Windows 桌面 Shell"] --> App
    App --> Playback["播放编排与音源解析"]
    App --> Storage["Drift 曲库、缓存、同步队列"]
    App --> Cloud["Dio 云仓库"]
    Cloud --> Server["现有 Go API<br/>账号、歌单、同步"]
    Playback --> Engine["播放引擎适配"]
    Playback --> Source["目录请求与 LX 运行时"]
    Engine --> Mac["macOS AVPlayer"]
    Engine --> Win["Windows WinRT MediaPlayer<br/>候选，待实测"]
    Playback -->|状态与曲目| Session["系统媒体会话"]
    Session -->|播放指令| App
    Session --> System["macOS 正在播放 / Windows SMTC"]
    System --> Session
```

## 工程与依赖

| 层 | 桌面端落点 |
| --- | --- |
| 应用入口 | `mobile/lib/app/` 共享启动流程。启动时根据实际宿主选择实现，通过 Riverpod 注入。把音频引擎、系统媒体、LX、后台备份、更新等能力分别开关，并在路由和设置入口读取相同的能力状态。 |
| 桌面界面 | 在 `mobile/lib/` 增加桌面 Shell 与必要的桌面视图。沿用 go_router 路由名和业务入口，让侧栏与常驻播放条包住内容区。复用 `NoraTokens.of(context)` 与共享组件，窗口收窄时让队列和歌词面板进入抽屉。用 `Shortcuts`、`Actions` 和焦点管理接入 `⌘K` / `Ctrl+K`、键盘导航和播放控制。 |
| 业务层 | 复用 `domain/`、各功能的应用服务、`PlaybackService`、`TrackResolver`、换源编排和云同步逻辑。桌面视图通过 provider 读取状态并发起操作。 |
| 基础设施与原生入口 | 在 `infrastructure/` 放跨平台接口与适配实现。`mobile/macos/` 的 Swift 宿主与 `mobile/windows/` 的 C++ 宿主负责权限、窗口和系统 API。需要结构化双向通信时用现有 Pigeon 工具生成对应的宿主代码。 |

现有 `main.dart` 把 NAS 调度和语音预热放在 `!isIOS` 分支。应用根组件用同类条件挂载 Android 更新和权限引导，目录请求也在非 iOS 上装配 Android Pigeon 实现。第一步将这些调用改为按能力装配，桌面目录请求先使用现有的纯 Dart `LocalRequestScheduler`。现有 NAS 后台任务明确在 Android 注册，macOS 的调度行为另行适配。[启动流程](../mobile/lib/main.dart#L96) · [应用根组件](../mobile/lib/app/app.dart#L185) · [目录调度装配](../mobile/lib/infrastructure/network/catalog_network_providers.dart#L11) · [Workmanager 0.10.10][workmanager] · [Pigeon][pigeon]

桌面 Shell 参考工作区的 `docs/prototypes/desktop-app-prototype.html` 草稿，采用侧栏、歌曲列表、播放条和队列或歌词面板。原生标题栏作为首发默认。内容用 `LayoutBuilder` 按窗口约束布局，歌曲列表按需构建，搜索框和输入控件拥有自己的键盘焦点。最小化时继续播放并暂停不可见的界面动效。退出时保存队列和进度，下次打开恢复到暂停状态。首发验证浅色与深色、文本放大、键盘焦点、窄窗口和高 DPI。[现有路由](../mobile/lib/routing/app_router.dart#L198) · [Flutter 快捷键][shortcuts] · [仓库 UI 指南](../skills/ui-ux-pro-max/SKILL.md)

## 播放与在线音源

保留 `PlaybackService` 为应用侧入口，优先复用 `AudioPlaybackService`、缓存、队列及进度恢复。现在的 `NoraAudioHandler` 同时持有 `AudioPlayer`、缓存源和系统媒体状态。第一步在现有服务周围切出两个接点。引擎负责加载本地文件或流、播放、暂停、跳转、音量和状态事件。系统媒体会话发布元数据与状态，并把媒体键指令送回统一的播放控制逻辑。每个应用进程维护一份播放状态和队列。保留现有接口形状，根据双端试验结果隔离引擎专有的状态类型。[播放接口](../mobile/lib/features/player/application/audio_playback_service.dart#L105) · [现有 Handler](../mobile/lib/features/player/application/audio_playback_service.dart#L1112) · [缓存音频源](../mobile/lib/features/player/data/audio_file_cache.dart#L1505)

| 平台 | 播放引擎 | 系统媒体会话 |
| --- | --- | --- |
| macOS | 沿用 `just_audio` 的 macOS 实现，先覆盖本地文件、在线流与基本拖动。iOS 专用文件播放器与会话管理继续独立。 | 仓库内的 `audio_service` 已声明 macOS 宿主，先验证它的 Now Playing 和媒体键回调。 |
| Windows | 首选验证 `just_audio_windows` 0.2.4，通过 WinRT `MediaPlayer` 复用现有 Dart 调用。 | 先验证 `audio_service_win` 与仓库本地 `audio_service` 的兼容性，需要时用 `GetForWindow` 自建 SMTC 桥接。0.2.4 关闭了播放器对 SMTC 的自动接管，由 NoraMusic 发布一个会话，并把媒体键送回同一份队列。 |

桌面启动把 `AudioService.init` 与移动端音频中断配置分开。Windows 在注册媒体会话实现之后初始化它，音频焦点与中断处理由平台能力决定。[现有初始化](../mobile/lib/main.dart#L139) · [audio_session 平台声明][audio-session] · [仓库 audio_service 平台声明](../mobile/packages/audio_service/pubspec.yaml#L50) · [Windows 媒体会话插件][audio-service-win] · [Windows 播放器变更记录][windows-player] · [Windows SMTC][smtc] · [Win32 SMTC 桥接][smtc-win32] · [Apple Now Playing][now-playing]

Windows 的首要选型门槛是 **真实在线地址能否稳定播放和拖动**。`just_audio_windows` 文档将字节流标为未测试，请求头一栏也未承诺原生支持。`just_audio` 的请求头和 `StreamAudioSource` 可经本机 HTTP 代理，所以应测试实际 URL 到解码器的整条链路。用相同样本在两端验证 MP3、AAC/M4A、FLAC、本地文件、实际在线 URL、需要请求头的受控样本、HTTP `Range`、连续切歌、断网恢复和缓存回退。HLS 按首发音源实际所需纳入。macOS 保留 App Sandbox，在 Release 包验证出站请求。沿用回环代理时，把监听限定在回环地址，并验证入站权限和 ATS 本地网络策略。[just_audio 请求头和缓存说明][just-audio] · [Windows 适配器功能表][just-audio-windows] · [Flutter macOS 权限][flutter-macos-build] · [Apple ATS 本地网络配置][apple-ats]

如果直连和拖动通过，桌面首发可把边播边写缓存放在后续迭代，离线播放走本地文件链路。若 WinRT 无法覆盖首发所需的格式或在线链路，用同一组样本评估 `just_audio_media_kit`。它需要随包提供 `libmpv`，选用前核对与锁定版 `just_audio` 的 API 兼容性、安装包体积和实际构建产物的再分发许可证。[just_audio_media_kit][media-kit] · [mpv 项目许可证说明][mpv-license]

目录搜索、封面与歌词复用现有 `MusicPlatformStrategy` 适配器。`TrackResolver` 解析在线曲目的播放地址依赖 LX 音源运行时，现有宿主覆盖 Android 和 iOS。macOS 先从 iOS Swift 宿主中提取平台通用的 QuickJS、协议和 HTTP 桥接代码。Windows 通过 Pigeon C++ 实现同一 `LxRuntimeGateway`。原版 QuickJS 文档列出的 Windows 路径是 MinGW 交叉编译，现有 C 桥的计时也需要适配。首轮验证当前版本能否接入 Windows 构建，遇到工具链阻碍时评估有 MSVC 支持的 QuickJS-NG，并用同一组 LX 输入校验结果与取消行为。[目录注册](../mobile/lib/data/catalog/platform_registry_impl.dart) · [曲目解析](../mobile/lib/domain/services/track_resolver.dart#L175) · [现有 Swift 宿主](../mobile/ios/Runner/NoraLxRuntime.swift) · [QuickJS 上游][quickjs] · [QuickJS-NG 发布记录][quickjs-ng] · [Pigeon][pigeon]

两个桌面宿主在工作线程执行脚本，继承现有超时、内存限制、受控 HTTP 和日志脱敏约定。首发以选定音源完成搜索 → 解析 → 播放为目标。原型里的插件市场、第三方仓库和多插件优先级可沿现有目录注册和 LX 运行时接口扩展。[LX 接口](../mobile/lib/domain/services/lx_runtime_gateway.dart) · [当前 QuickJS 桥](../mobile/ios/Packages/NoraQuickJS/Sources/NoraQuickJS/NoraQuickJS.c#L16)

## 本机数据与云同步

桌面使用现有 `drift_flutter` 和 SQLite 迁移。数据库、曲库索引和设置放在用户级应用数据目录，macOS 用容器内的 Application Support，Windows 用 `LocalAppData`。缓存独立存放，下载内容和用户授权的媒体目录分别管理。在 macOS 沙箱中，文件夹选择后保存安全作用域书签，重启时恢复访问，并在扫描或播放期间持有访问权限。Windows 以用户选定的目录作为索引根，按本地文件系统规则规范化路径。首发先支持手动选目录和增量重扫，在后台分批扫描，接入现有 `LocalTagReader` 读取标签。验收覆盖中文路径、目录移动或失联、重复扫描，以及安装包里的 SQLite 加载和迁移。[Drift 桌面支持][drift] · [数据库入口](../mobile/lib/infrastructure/persistence/nora_database_connection.dart) · [本地曲库](../mobile/lib/features/library/application/local_music.dart#L112) · [Apple 沙箱文件访问][apple-files] · [Windows 用户目录][windows-folders]

账号继续用 `CloudRepository` 和 `SecretStore`，在实际安装包验证 macOS Keychain 与 Windows 安全存储的写入、重启读取和登出删除。桌面复用自托管服务器地址配置。公网账号连接按 HTTPS 验收，局域网 HTTP 部署单独核对客户端策略与 macOS 签名包行为。[云仓库与凭据](../mobile/lib/data/cloud/cloud_repository.dart#L15) · [服务端部署方式](../README.md#部署云服务) · [macOS Keychain][secure-storage] · [Windows 安全存储][secure-windows]

曲库先本地写入。同步队列继续处理在线曲目的收藏、歌单和支持的最近播放记录。每台设备有独立设备标识，收到在线歌曲的 `SongKey` 后由本机重新解析。本地专属曲目沿用现有同步过滤规则。外部文件用本机索引标识关联目录和相对路径，音频文件、绝对路径、目录授权、音源脚本和临时播放 URL 保存在设备上。首发验收包括同账号手机和电脑的双向编辑、离线重连和账号切换。[现有同步设计](noramusic-cloud-sync-design.md) · [同步曲目范围](../mobile/lib/data/cloud/sync_entities.dart#L21) · [同步载荷过滤](../mobile/lib/data/cloud/sync_service.dart#L37)

## 构建与发布

沿用同一 Flutter 版本，在 macOS runner 上用 Xcode 构建，在 Windows runner 上用 Visual Studio 的 C++ 桌面工作负载与安全存储插件要求的 ATL 库构建。为桌面单独配置构建任务，PR 保存测试产物，可信发布任务以同一 Git tag 签名并上传两个桌面安装包。[Flutter macOS 工具链][flutter-macos-setup] · [Flutter Windows 工具链][flutter-windows-setup] · [Windows 安全存储构建要求][secure-windows] · [GitHub Actions runner][github-runners] · [现有发布流程](../.github/workflows/release.yml)

| 平台 | 建议首发分发 |
| --- | --- |
| macOS | GitHub Releases 直发 `.dmg`。使用 Developer ID、Hardened Runtime、Apple 公证并附加票据。对签名产物验证首次启动、网络、目录授权和媒体键。 |
| Windows | GitHub Releases 直发签名 `.exe` 安装包。将 Flutter 应用、插件 DLL、资源与所需的 VC++ 运行时一起交付，在干净的 Windows 环境验证安装、覆盖升级和卸载。 |

[Apple Developer ID 与公证][notarization] · [Flutter Windows 分发][flutter-windows-build] · [Windows SignTool][signtool]

首发用发布页下载安装，桌面自动更新在安装链路稳定后再设计。现有更新接口、客户端校验和维护工具针对 Android APK 与 ABI。桌面要接入自托管更新时，新增按 `platform + arch + channel` 选择的版本化清单，并把目标平台、架构、渠道和摘要纳入签名数据。Windows 安装签名与 macOS 公证各自独立校验。Mac App Store 作为后续发行选项，届时依据审核条款评估外部可执行音源脚本与商店更新机制。[Android 更新客户端](../mobile/lib/data/services/update_repository.dart) · [后端发布验证](../backend/internal/maintenance/maintenance.go#L124) · [Apple App Review 2.4.5、2.5.2][app-review]

## 实施顺序与验收

| 阶段 | 交付 | 验收 |
| --- | --- | --- |
| P0 双端技术验证 | 在现有 Flutter 工程生成 macOS 和 Windows runner，装配桌面所需的最小 provider，比较播放引擎。 | 两个 Release 构建可启动并打开 Drift，能播本地文件和受控在线流，验证真实音源样本的请求、拖动与错误时序。LX 最小样例能在两套宿主取消并正确释放。 |
| P1 可发布桌面首版 | 桌面 Shell、指定目录曲库、搜索和选定在线音源、当前队列、播放条、歌词、收藏与歌单同步。接入系统媒体键与进度恢复。 | 断网可播导入文件。联网时能从搜索开始真实播放，并和手机双向同步。系统媒体键、最小化、退出再打开、大小窗口和文本缩放都通过。签名安装包通过干净环境安装和升级验证。 |
| P2 扩展桌面能力 | 按需求增加桌面自动更新、插件市场、托盘或菜单栏、悬浮歌词和高级音效。 | 每项由对应平台的实现和实机结果决定可用状态。 |

开始 P0 时，在 `mobile/` 下用 `flutter create --platforms=macos,windows .` 生成入口并检查模板差异。两个宿主各自运行 `flutter build macos --release` 或 `flutter build windows --release`。先用本地文件和固定的在线测试音频验证解码，再通过 `LxRuntimeGateway` 验证一条真实音源解析与播放链路。[Flutter 添加桌面平台][flutter-desktop]

实现时按仓库要求运行 `flutter analyze --no-fatal-warnings --no-fatal-infos` 与相关现有测试。共享启动和播放装配改动需要复跑 Android、iOS 的启动和播放流程。macOS 和 Windows 的原生行为以签名安装包验证。本文结论来自仓库源码与上游文档，引擎、LX 宿主和系统集成的最终选型以 P0 的运行结果为准。[仓库验证要求](../AGENTS.md#5-验证要求)

[flutter-desktop]: https://docs.flutter.dev/platform-integration/desktop
[flutter-platforms]: https://docs.flutter.dev/reference/supported-platforms
[flutter-macos-setup]: https://docs.flutter.dev/platform-integration/macos/setup
[flutter-macos-build]: https://docs.flutter.dev/platform-integration/macos/building
[flutter-windows-setup]: https://docs.flutter.dev/platform-integration/windows/setup
[flutter-windows-build]: https://docs.flutter.dev/platform-integration/windows/building
[shortcuts]: https://docs.flutter.dev/ui/interactivity/actions-and-shortcuts
[pigeon]: https://pub.dev/packages/pigeon/versions/29.0.4
[workmanager]: https://pub.dev/packages/workmanager/versions/0.10.10
[just-audio]: https://pub.dev/packages/just_audio/versions/0.10.6
[just-audio-windows]: https://pub.dev/packages/just_audio_windows/versions/0.2.4
[audio-session]: https://pub.dev/packages/audio_session/versions/0.2.4
[audio-service-win]: https://pub.dev/packages/audio_service_win
[windows-player]: https://pub.dev/packages/just_audio_windows/changelog#024
[media-kit]: https://pub.dev/packages/just_audio_media_kit/versions/2.1.0
[mpv-license]: https://github.com/mpv-player/mpv/blob/master/Copyright
[quickjs]: https://bellard.org/quickjs/quickjs.html
[quickjs-ng]: https://github.com/quickjs-ng/quickjs/releases
[smtc]: https://learn.microsoft.com/en-us/windows/apps/develop/media-playback/integrate-with-systemmediatransportcontrols
[smtc-win32]: https://learn.microsoft.com/en-us/windows/win32/api/systemmediatransportcontrolsinterop/nf-systemmediatransportcontrolsinterop-isystemmediatransportcontrolsinterop-getforwindow
[now-playing]: https://developer.apple.com/documentation/mediaplayer/mpnowplayinginfocenter
[apple-ats]: https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking
[drift]: https://pub.dev/packages/drift_flutter/versions/0.3.1
[apple-files]: https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox
[windows-folders]: https://learn.microsoft.com/en-us/windows/win32/shell/knownfolderid
[secure-storage]: https://pub.dev/packages/flutter_secure_storage/versions/10.3.4
[secure-windows]: https://pub.dev/packages/flutter_secure_storage_windows/versions/4.1.0
[github-runners]: https://docs.github.com/en/actions/how-tos/write-workflows/choose-where-workflows-run/choose-the-runner-for-a-job
[notarization]: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
[signtool]: https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool
[app-review]: https://developer.apple.com/app-store/review/guidelines/
