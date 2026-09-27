# BUG-15 实际播放时长同步

验证日期：2026-09-28（本地时间）。依赖 BUG-01、P0-05A 已完成。

## 问题证据

用户报告酷我飙升榜《弯弯的月亮》等歌曲时长不一致。

代码中确认存在以下缺陷：

- `NoraAudioHandler` 接收引擎 `durationStream` 后只更新系统 `MediaItem`。
- `PlaybackService` 未向 `PlayerNotifier` 暴露媒体信息流，页面一直读取目录时长。
- `seekTo` 使用队列快照时长；目录时长缺失时队列人为填入三分钟，
  导致显示和实际音频可能不一致，拖动比例也可能错误。

酷我榜单走 `KwDiscoveryCatalog.chartTracks`，复用 `KwCatalogJsonMapper`，
其 `DURATION`/`duration` 按秒转换；现有单位转换测试通过。本次不改变平台解析规则。
没有取得问题歌曲的真实解析资源，不能据此排除不同版本、试听片段或错误资源。

## 修复

1. `PlaybackService` 暴露当前 `MediaItem` 与更新流，仍由应用服务封装播放器访问。
2. `PlayerState` 单独保存会话时长；页面和比例拖动统一使用它，尚未获得时回退
   到目录时长，全部缺失则显示 `--:--`，禁止比例拖动，不再伪造三分钟。
3. 音频加载成功时使用引擎返回的时长；后续时长变化继续同步。排队回调读取
   引擎当前快照，忽略空或非正值。旧加载完成、停用和释放不会复活旧会话。
4. 切歌清空实际时长；加载中及失败后不接受媒体更新，并校验媒体 ID。
   进度条随歌曲 ID 重新创建，避免保留上一首拖动状态。
5. 拖动采用毫秒计算并裁剪范围；歌词秒数跳转也按已知实际时长裁剪。
   当前解析取消及 deadline 沿用 BUG-14，不添加新的请求或重试。
6. 不把实际音频时长写回原始 Track、收藏或目录缓存，避免试听片段污染完整版元数据。

页面已有并行视觉修改，本次仅更换时长来源、未知占位及进度条状态归属，
不整体格式化或覆盖页面。测试中注入假 AudioPlayer，不增加生产依赖。

## 验证结果

最终定向命令（工作目录 `mobile/`）：

```sh
flutter test --no-pub test/features/player/audio_duration_test.dart test/features/player/player_notifier_test.dart test/library/local_music_player_test.dart test/data/catalog/kw_catalog_mapper_test.dart
```

42 项通过。覆盖：

- 引擎时长比目录更短或更长时，页面与 seek 使用同一时长。
- 加载后才到达时长、未知/零/负时长、毫秒精度、越界定位。
- 旧曲目回调、旧加载完成、停止和失败后的迟到结果。
- 页面真实显示与进度条点击、原始曲目记录不被覆盖。
- 本地歌曲、歌词、播放队列及酷我时长单位转换回归。

7 个修改 Dart 文件定向分析无问题，`git diff --check` 通过。
扩展回归 109 项通过，1 项失败：`playback_options_test.dart` 的歌曲信息页
`pumpAndSettle` 超时。BUG-14 时已发现该问题，本次仅给其假 PlaybackService
补齐新接口，不修改断言。

## 构建阻塞与下一步

`flutter build apk --debug --no-pub` 失败，检查定位到并行 UI 改动：

- `search_page.dart` 第 189、338、339 行附近的语法错误。
- `catalog_widgets.dart` 第 546 行使用不存在的 `Track.artist`。

这两个文件不属于本次修改范围，保留原状。未产出可交付的新 APK；
已有构建目录中的旧 APK 不能视为包含本次修复。也未安装或真机复验。

待相关 UI 修正后重跑构建及定向测试，再安装验证用户的酷我榜单路径。
若仍有时长或内容不一致，应进一步对比曲目 ID、歌手/版本、目录时长和
实际音频时长，不能用改显示数字掩盖解析到片段或错误版本的问题。

并行新增的 `PlayerPageEnhanced` 尚未接入当前播放器路由，未纳入本次修改；
将来切换路由时也应使用 `PlayerState.duration`，而不是重新读取目录时长。
