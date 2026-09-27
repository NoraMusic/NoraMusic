# FEAT-03 音质与音效

日期：2026-09-27。

## 范围

在生产 Flutter 客户端接通已有音质与音效页，不修改 Android 原型。
依赖 P0-05E、BUG-01、BUG-05 已完成；不推进 P1-06/P1-07 的完整交付状态。

## 实现

- `AudioEffectSettings` 统一保存质量、十段增益、预设、自定义曲线及 DSP 参数；校验版本、长度和数值范围。
- 复用已完成启动恢复的 Drift 本地文档存储，使用独立 `audio-effects` 文档，不访问云服务。
- 页面仅调用 Riverpod 控制器；120ms 合并连续修改，写入有界、串行、可重试，旧代次结果不覆盖新状态。损坏文档不会被默认值自动覆盖，需显式确认重置。
- 流畅、高品、无损分别请求 `128k`、`320k`、`flac`，下一次播放生效。显式偏好不会被曲目更高质量提示升级，也不会静默降级；脚本不支持时沿用解析错误。
- 原生插件绑定已有 just_audio 播放会话，随会话替换释放并重新应用；FlutterEngine 持有插件，页面退出或 Activity 重建不另建播放器。
- Android 28+ 使用 DynamicsProcessing 十段 EQ，低音增强叠加前三段，正增益预留输入余量。声道平衡衰减对应声道，不通过放大另一声道实现。
- 混响只启用设备实际提供的 insert-capable PresetReverb，辅助型混响不能伪装成已接入。设备不支持时禁用并说明原因。
- 原有未实现的“响度均衡”改成实际单段动态压缩，明确区别于跨曲 ReplayGain/LUFS 标准化。
- 切换预设不丢失自定义曲线；全部重置需确认。修正滑杆显示与触摸映射，保存状态行始终占位。
- 原生请求携带截止时间和递增版本；过期/迟到请求不应用。应用失败释放部分效果，页面展示错误和重试。

## 验证

```bash
cd mobile
flutter test test/features/settings test/domain/services/track_resolver_test.dart \
  test/features/player/player_notifier_test.dart test/library/library_persistence_test.dart
flutter test integration_test/audio_effects_device_test.dart -d <device>
flutter build apk --debug --no-pub
```

- 53 项定向测试通过：质量选择、数据库重开、保存/应用失败重试、自定义曲线恢复、快速修改、旧会话结果丢弃、损坏数据保护、重置及滑杆端点与稳定布局。
- 组件矩阵覆盖 320/430/800 逻辑像素，明暗主题和 1.5 倍文字，未发现溢出；不支持状态有独立测试。
- 1 项 Android 15 真机集成测试通过：静音立体声 WAV 创建真实 just_audio 会话，调用实际 EQ、低音、平衡、压缩与条件混响，验证重建会话、恢复平直及释放。
- AGT-AN00 真机页面检查通过，预设曲线、DSP 开关及平衡滑杆正常显示。镜像已在 Codex 内置浏览器打开；设备截图与本机调试证据不进入仓库。
- 定向静态分析通过，Debug APK 构建成功。构建仍有既存 record_android Kotlin 插件迁移提示。

## 边界

- 不承诺所有 Android 设备具备相同 DSP，Android 28 以下不提供此十段实现。
- 设备集成测试证明原生会话/API 应用链路，不代替声学测量或主观听感评估；蓝牙、USB、不同厂商设备未全覆盖。
- 不切换当前歌曲资源，不更改下载音质策略，不实现输出设备 A/B 对比或跨曲响度分析。
- 本任务未运行全仓库测试；既有并行工作区改动保持原样。
