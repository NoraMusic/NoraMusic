# BUG-10 播放器封面补查

## 原因

播放器原先直接将 `catalogTrack.coverUrl` 交给 `NetworkImage`，
列表返回的小封面也因此被放大用于主封面。
主封面没有主动模糊处理；背景的模糊效果是独立的装饰层。
图片来自音乐目录平台，并非额外搜索的配图。

现有 `KwDiscoveryCatalog.songCover` 已通过酷我 `pic.web`
请求 `pictype=500`、`size=500`，但播放器没有消费该能力。
仅凭截图无法确认这首歌原始图片的实际像素，不能保证所有平台都返回高清图。

## 修改

- 播放器消费既有 `catalogTrackCoverProvider`，优先展示补查封面。
- 加载中、接口错误、不支持或无结果时沿用歌曲原有封面地址。
- 复用目录仓库、缓存、scheduler、30 秒 deadline 与取消机制。
- Provider 按 Track 隔离，切歌后的旧结果不覆盖新歌曲。
- 不改写平台图片 URL，不生成图片，不改变歌曲来源与播放流程。
- 本次失败回退指封面地址补查失败；图片 CDN 下载失败仍遵循既有占位逻辑。

## 验证

2026-09-27：

- `flutter test test/features/player/player_cover_test.dart`：3 项通过。
  覆盖封面升级、接口失败回退、切歌迟到结果隔离。
- 定向静态分析无问题。
- Debug APK 构建成功。首次构建遇到并行目录 UI 修改中的 `NoraSpacing.s10`
  未定义，检查时该修改已更新为 `s12`，重跑成功；本任务未修改该文件。
- 尚未安装或进行真机图片清晰度对比，不宣称截图中歌曲已现场验证。
