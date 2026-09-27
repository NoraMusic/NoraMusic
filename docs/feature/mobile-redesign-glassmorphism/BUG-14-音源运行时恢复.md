# BUG-14 切歌时音源运行时恢复

日期：2026-09-27。依赖 BUG-01、P1-05 均已完成。

## 现象与证据

用户报告：发现页酷我飙升榜切到《弯弯的月亮》时出现
`runtime not ready for this generation`，上一首正常，重新激活音源后恢复。

原生 `LxHostGateway.requestMusicUrl` 在以下任一条件成立时返回
`StaleGeneration`：请求代次与宿主不同、宿主不是 ready、服务连接为空。
此前 Dart 桥把该错误映射为普通初始化失败，解析调用没有按运行时故障恢复并重试。

已获得 URL 的上一首由播放器播放，不需要持续调用脚本；下一首解析则需要就绪的
脚本运行时。因此上述现象与运行时状态不一致相符，但并不能单凭错误确定是
Android 回收进程、连接断开还是其他状态竞争。本次未采集故障设备日志。

## 实现

- 桥将 `StaleGeneration` 映射为 `SourceRuntimeUnavailable`，使用中文提示；
  按错误码判断，不匹配英文文案。普通资源失败、超时和限流不触发重新激活。
- 明确的运行时未就绪或崩溃走既有单次自动恢复额度。同一故障代次的并发请求、
  崩溃事件和迟到错误共用恢复 Future，不重置额度、不自动切换其他脚本。
- 恢复成功后当前解析最多重试一次。恢复失败或额度耗尽后明确失败，
  等用户显式重试或重新激活，不循环重建。
- 解析共用 20 秒单调时钟预算，覆盖启动等待、恢复等待和两次解析。
  自动恢复本身另有最多 20 秒预算，以便一个等待者取消时不破坏其他请求。
- 播放取消贯穿解析流程；取消或未成功结算时发送带 requestId 和代次的原生取消。
  恢复中的新解析等待握手；手动停用立即撤销代次，旧握手不能重新启用音源。
- 手动操作意图、脚本 ID、哈希和代次共同防止旧请求重启新源。
  恢复前重新读取并校验脚本记录，恢复后重新校验平台和音质能力。
- 桥验证响应 requestId 和代次；由宿主标记成功 URL 的真实代次，
  TrackResolver 在写缓存前再次校验当前脚本与代次，不把旧 URL 标成新结果。

未修改原生协议、原型、参考工程、UI、下载或平台请求限额。

## 验证

在 `mobile/` 执行：

```sh
flutter test --no-pub test/features/sources/source_manager_notifier_test.dart test/features/sources/pigeon_runtime_recovery_test.dart test/domain/services/track_resolver_test.dart test/domain/services/runtime_call_test.dart
flutter build apk --debug --no-pub
```

- 核心 57 项通过：单次恢复、恢复额度、非运行时错误、并发与迟到错误、
  崩溃事件竞争、新请求等待、取消、预算扣除、超时、停用切源、音质复核、
  桥错误映射、响应身份及缓存代次等。
- 本次变更的 12 个 Dart 文件定向 `dart analyze` 无问题。
- Debug APK 构建成功，产物为 `mobile/build/app/outputs/flutter-apk/app-debug.apk`。
- `git diff --check` 通过。

扩展回归范围为音源目录、解析器、运行时登记与状态模型、播放器状态、
  播放选项及本地播放：165 项通过、2 项失败。

1. `sources_page_test.dart` 的主题对比度断言实际为 4.3553，低于 4.5。
   该测试只读取颜色，不运行本次恢复逻辑。
2. `playback_options_test.dart` 的歌曲信息页面在第 318 行
   `pumpAndSettle` 超时。此测试使用假的 PlaybackService，未调用真实解析器，
   不改写该断言掩盖问题。

全量 `dart analyze` 报告音乐库页面的 3 项未使用导入警告。
上述 UI 文件有其他并行改动，本次保留原状；不能将扩展回归描述为全部通过。

## 验证边界

没有安装 APK，也没有进行本次真机连续切歌、后台进程回收或锁屏播放验证。
后续应安装新版后重复用户的榜单切歌路径，并记录原生 phase、generation
和连接事件，以进一步定位最初失效原因。诊断不应记录签名 URL、脚本凭据或
未脱敏的接口响应。
