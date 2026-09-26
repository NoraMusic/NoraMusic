# BUG-01 歌单播放调试修复

日期：2026-09-27。范围：修复现有未提交播放链路中的点歌失败，不代表 P1-06、P1-07、P1-08 全量交付。

## 故障原因

1. LX `musicUrl` 请求错误地将曲目字段平铺到 `info`，并追加 `quality`。脚本实际需要 `info.type` 和 `info.musicInfo`，因此已激活的真实音源仍无法取得歌曲 ID。
2. 解析失败后，播放器迟到的 idle/position 事件清除了错误反馈；再次点击播放只恢复空播放器，造成界面看似播放但没有音频。
3. 修复协议后，部分音源返回 HTTP 音频地址，被 Android Network Security Config 拒绝。
4. Release 资源裁剪还会移除 audio_service 按名称查找的通知控制图标，使系统媒体动作初始化失败。

## 修复

- Kotlin 向 preload 独立传递音质，JS 构造 `{type, musicInfo}`；拒绝无效元数据和音质，响应使用原始请求音质。
- 播放解析期间保留 loading，抑制同曲重复点击；失败状态不再被迟到事件覆盖，重试重新解析资源。
- 使用 generation 丢弃过期结果；失败清理保留原始错误并限制停止等待时间。
- 音频尚未加载时不恢复空播放器；异步播放错误进入状态流。
- 播放器接入现有应用日志实例，按阶段记录脱敏错误；未激活音源时给出可操作提示。
- 保留 audio_service 的七个动态引用图标，避免 Release 裁剪。

## 明文策略例外

用户于 2026-09-27 明确要求 Debug 和 Release 均允许明文 HTTP，因此将主资源配置的 `base-config.cleartextTrafficPermitted` 设为 `true`，两种构建共用此配置。

这是应用级 Android 明文策略放开，并非按文件类型仅放开音乐。HTTP 不提供传输机密性或完整性；原有设计中的全局禁止明文要求在此按用户授权调整。HTTPS 的证书信任配置未改变，没有添加自签名信任、关闭证书验证或强制 HTTPS 降级。LX HTTP bridge 自身的校验、网络客户端和凭据隔离保持不变。

## 验证

在 `mobile/` 执行：

```sh
flutter test test/features/player test/domain/services/track_resolver_test.dart test/features/sources/source_manager_notifier_test.dart test/core/debug/debug_overlay_test.dart
node --test test/infrastructure/lx/preload_contract_test.mjs
dart analyze lib/features/player/application/audio_playback_service.dart lib/features/player/presentation/player_notifier.dart lib/core/logging/app_logger_provider.dart lib/main.dart test/features/player integration_test/lx_runtime_integration_test.dart
flutter build apk --debug
flutter build apk --release
```

- Flutter 定向测试 37 项通过，preload 协议测试 3 项通过，定向静态分析无问题。
- 两种 APK 构建成功；检查 APK 内实际配置，均为允许明文。Release Manifest 引用该配置，七个通知控制图标仍存在。
- 手机安装并保留 Debug 包。真实导入音源成功解析并加载音频，同一首歌的系统媒体进度从约 5 秒推进至 31 秒，缓冲持续增长，AudioTrack 显示 started。
- 系统暂停命令后状态为 PAUSED；随后已发送恢复命令，后续检查应用处于 PLAYING。因用户同时切歌，不将后续状态单独视为同曲恢复的完整自动化证明。
- `git diff --check` 通过。未提交代码，未收录真实音源脚本、音频 URL、设备日志或用户媒体。

## 验证边界

- 已增强 LX 真机集成测试的协议断言，但本次未运行完整 `lx_runtime_integration_test.dart`；真实音源播放和 preload 单测提供本次桥接修复的验证。
- Release 仅完成构建及包内配置、资源检查，没有替换手机上的 Debug 包，也没有声明 Release 真机播放验收。
- 导入与激活仍是分开的操作；应用重启后的自动激活、完整播放队列及整单播放不在本次范围。
- 用户正在开发的悬浮调试窗口仍由 DEV-01 跟进，其文本选择 Overlay 和布局问题不在本次修复范围。
- P1-06、P1-07、P1-08 状态保持不变。
