# NoraMusic 发热排查报告

2026-12-01 检查了仓库提交 `b48bd23` 的 Flutter 客户端及相关 Android、iOS 原生代码。真机测试使用第 8 代 iPad（iPadOS 26.7.3）上已安装的 NoraMusic 0.1.0（构建号 1）。

## iPad 真机结果

iPad 通过数据线连接。打开应用后，屏幕显示「本地音乐库读取失败，原有数据未被覆盖」。在设备上点「重试」后，仍停留在同一页面。

| 观测项 | 结果 |
| --- | --- |
| Instruments 采样 | 约 13.7 秒，覆盖应用启动和错误页 |
| CPU | 活动集中在启动的几秒内，随后回落至零星活动 |
| 系统热状态 | 全程为 `Nominal`（正常） |
| GPU 与整机耗电率 | 本次 Metal 轨道无数据。设备接线充电，Power Profiler 的整机耗电率读数无法用于估计电池消耗 |

发现页、在线播放、本地播放和锁屏场景都受曲库初始化失败阻塞。反馈发烫的手机也未取得样本。当前真机记录只反映这台 iPad 的启动阶段。 [Apple Power Profiler 说明](https://developer.apple.com/documentation/xcode/measuring-your-app-s-power-use-with-power-profiler)

iPad 上的 `nora_library.sqlite` 文件存在，大小约 1.3 MB。目录定位、数据库加载、文档校验和旧主题迁移期间的异常都会进入同一个错误页面，具体失败点仍待确认。 [曲库启动](../mobile/lib/app/library_bootstrap.dart#L33) · [文档校验](../mobile/lib/features/library/application/library_persistence.dart#L38)

## 发热候选路径

### 亮屏静置时持续绘制背景

发现页、搜索页等共用的页面背景会挂载 `AmbientBlobs`。光斑动画每 32 秒循环一次，期间逐帧重绘三个径向渐变。页面可见且系统允许动画时，音乐暂停也会持续绘制。播放期间迷你播放器还有封面旋转和进度动画，部分播放主题增加大面积封面模糊、扫光或流光。亮屏静置也发热时，优先检查这一段渲染负荷。 [共享背景](../mobile/lib/designsystem/nora_backdrop.dart#L57) · [光斑动画](../mobile/lib/designsystem/ambient_blobs.dart#L28) · [迷你播放器](../mobile/lib/features/player/presentation/global_player_bar.dart#L278) · [播放背景](../mobile/lib/features/player/presentation/player_backdrop.dart#L73)

### 收听统计频繁落盘并触发全量云同步

收听统计每 5 秒采样一次。播放中数值变化时，客户端会序列化并保存整份本地收听历史。账号已登录且开启云同步时，历史变更进入同步队列，还可能立即触发同步。

常驻同步器每 30 秒检查是否符合执行条件。正常完成的一轮在上传前后各拉取一次全量快照，上传队列为空时也会拉取。收听历史和云端数据量越大，序列化、数据库操作及网络传输的开销越高。 [收听统计](../mobile/lib/features/library/application/listening_history.dart#L140) · [同步队列](../mobile/lib/data/cloud/sync_queue.dart#L40) · [同步定时器](../mobile/lib/data/cloud/sync_service.dart#L72) · [同步流程](../mobile/lib/data/cloud/sync_service.dart#L206) · [全量快照接口](../backend/internal/server/sync_v2.go#L183)

### 播放进度更新带动媒体会话和页面重建

流式播放的进度每秒更新数次。位置变化会生成新的播放状态并推送给系统媒体会话。播放页订阅整个播放器状态，歌词组件收到新进度后会重新定位当前行、匹配翻译并构建全部歌词行。封面页预建的相邻歌词页也会继续跟随进度。普通在线队列播放还会在可听的播放快照到来时遍历队列生成预取候选，长队列更容易放大这部分 CPU 开销。 [进度发布](../mobile/lib/features/player/application/audio_playback_service.dart#L992) · [系统媒体状态](../mobile/packages/audio_service/lib/audio_service.dart#L1131) · [播放页订阅](../mobile/lib/features/player/presentation/player_page.dart#L264) · [歌词页保留](../mobile/lib/features/player/presentation/player_page.dart#L602) · [歌词构建](../mobile/lib/features/player/presentation/centered_lyrics.dart#L175) · [预取候选](../mobile/lib/features/player/presentation/player_notifier.dart#L735)

### Android 普通暂停后继续持有唤醒锁

Android 播放服务进入播放状态时获取 `PARTIAL_WAKE_LOCK`。当前配置将 `androidStopForegroundOnPause` 设为 `false`，普通暂停会继续持锁，服务销毁时释放。这会限制设备进入低功耗状态，适合优先检查「播放过、已暂停、锁屏仍热」的场景。 [服务配置](../mobile/lib/main.dart#L56) · [获取与释放逻辑](../mobile/packages/audio_service/android/src/main/java/com/ryanheise/audioservice/AudioService.java#L707) · [销毁清理](../mobile/packages/audio_service/android/src/main/java/com/ryanheise/audioservice/AudioService.java#L360) · [Android 唤醒锁说明](https://developer.android.com/topic/performance/issues/excessive-wakelock)

### 音频缓存、音质与本地音频处理

- **Android 在线缓存**。自动缓存默认开启。可缓存的音频先写临时文件，再从文件读给播放器。完整且长度已知的文件还会再读取一遍以计算 SHA-256，并做格式校验。较大的音频会放大磁盘和校验开销。 [缓存设置](../mobile/lib/features/settings/presentation/settings_state.dart#L172) · [缓存入口](../mobile/lib/features/player/application/audio_playback_service.dart#L1464) · [临时文件读取](../mobile/lib/features/player/data/audio_file_cache.dart#L1142) · [写入与校验](../mobile/lib/features/player/data/audio_file_cache.dart#L1232)
- **iOS 在线音质**。LX 在线音源默认按音源声明从最高档尝试。支持时优先请求 24-bit FLAC，实际采用高档音频时可能增加传输和解码开销。 [iOS 播放配置](../mobile/lib/features/player/application/audio_playback_service.dart#L63) · [音质选择顺序](../mobile/lib/domain/services/track_resolver.dart#L92)
- **iOS 本地音频**。本地文件可走 `AVAudioEngine` 的混音、均衡和变速节点，播放中每 150 毫秒发布一次进度。锁屏播放本地文件时可检查这一段的 CPU 占用。 [本地音频链路](../mobile/ios/Runner/NoraFilePlayer.swift#L8) · [进度定时器](../mobile/ios/Runner/NoraFilePlayer.swift#L191)

## 真机复核顺序

定位并解除 iPad 的曲库初始化阻塞后，在同一台设备、相同亮度下做对照。功耗采样使用电池供电，播放对照尽量使用同一首歌和相同音质。

| 对照场景 | 重点信号 |
| --- | --- |
| 发现页亮屏静置，对比系统减少动态效果选项的开关状态 | Flutter 光栅线程、帧率和 GPU 活动 |
| 同一首歌亮屏播放，对比封面页与歌词页 | 界面重建、歌词构建和光栅开销 |
| 锁屏播放，对比本地与在线，再单独切换云同步状态 | CPU 活动、网络传输和磁盘 I/O |
| Android 暂停后继续锁屏 | 播放服务持锁时长及系统休眠状态 |
