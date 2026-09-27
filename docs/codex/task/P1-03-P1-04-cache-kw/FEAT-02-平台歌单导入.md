# FEAT-02 平台歌单导入

## 范围与参考

本任务实现 Flutter 音乐库的公开歌单导入，不修改原型或参考工程，
不推进 P2-01 全范围交付。

参考证据：

- `reference-project/NovaMusic/app/src/main/java/com/mynora/novamusic/feature/library/LibraryScreen.kt`
  的 `ImportPlaylistSheet`：平台选择、输入分享信息、提交导入。
- 同目录 `LibraryViewModel.kt` 的 `importPlaylist`：防重复提交、逐页读取、
  来源与歌曲 ID 去重、播放地址校验、整体写入与取消处理。
- `reference-project/NovaMusic/app/src/main/java/com/mynora/novamusic/data/catalog/DirectPlatformCatalog.kt`
  的 `openPlaylistReferencePage` 委托给 `PlatformDiscovery.openPage`。
- 同目录 `PlatformDiscovery.kt` 的 `parseReference`、`openPage`：
  域名识别、数字 ID、酷狗 gcid 与数字分享码的特殊处理。

参考工程存在实际实现，不是仅有页面占位；本次只参考行为与协议，不复制源代码。

## 实现

- `playlist_import.dart`：输入验证、完整链接与分享文本解析、预览服务。
  复用 `MusicCatalogRepository`，网络继续走现有缓存、调度和平台适配器。
- 复用工作区已有 `collectPlaylistTracks`，校验完整分页、重复页面、
  空页、映射警告与已知总量；按 SongKey 去重。
- 导入页显示读取数量、预览名称和前五首歌曲；确认前不写库。
  输入变更、平台切换、返回和取消均使旧读取失效。
- 读取总 deadline 为两分钟；持久化沿用本地存储十秒写入预算与串行队列。
  确认保存后进入不可取消的本地提交阶段，防止将已提交的写入误称为取消。
- 导入与收藏使用相同的平台/歌单稳定标识，不重复创建同一来源歌单。
  正在收藏的同一歌单需等收藏结束后再重试导入。
- 保存失败不提示成功，保留内存记录和稳定标识，可重试保存；
  应用已有本地保存失败提示与恢复入口继续生效。
- 导入保存标题、封面与曲目，音乐库详情使用既有真实播放入口。
  不保存短期播放地址，不触发下载。

## 输入与差异

- 支持酷我、酷狗、QQ、网易、咪咕数字歌单 ID 与含稳定 ID 的完整链接。
  支持网易 fragment 参数、QQ disstid、酷狗 specialid/gcid。
- 分享文本内可提取完整 HTTP(S) 链接；域名必须匹配所选平台。
  不任意访问用户给定 URL，不跟随未知重定向。
- 短链、酷狗数字分享码、汽水目前不支持。
  酷狗纯数字按 specialid 处理，不按 NovaMusic 的数字分享码解释。
- 不照搬导入时逐首解析播放地址：公开目录导入无需激活音源，
  实际播放仍通过既有 TrackResolver。
- 相同来源 ID 再次导入为幂等保存，不创建带数字后缀的副本，
  也不覆盖用户已经编辑的本地歌单；平台内容刷新不属于本任务。

## 验证

2026-09-27：

- `flutter test test/library/playlist_import_test.dart test/library/collect_playlist_test.dart test/library/library_persistence_test.dart`
  共 14 项通过。
- 导入测试覆盖五平台解析、恶意/不匹配域名、网易 fragment、
  酷狗 gcid、完整分页、取消迟到响应、deadline、失败重试、
  重复保存、数据库读取恢复、页面明确确认后才写入。
- 定向 `flutter analyze` 无问题。
- `flutter build apk --debug --no-pub` 成功；仅输出既有 Java 原生访问及插件 KGP 迁移提示。
- 尚未使用真实公开歌单逐平台联调，未安装真机或进行设备视觉验收。
  自动测试验证的是应用行为，不保证外部平台当前匿名接口可用性。
