# BUG-07 歌单榜单曲目完整性

日期：2026-09-27。范围：生产 Flutter 客户端的歌单、榜单详情分页。

## 对照依据

- `reference-project/NovaMusic/app/src/main/java/com/mynora/novamusic/feature/discover/DiscoverScreen.kt`：
  `loadMoreDetail`、滚动加载、已加载数量与总数展示。
- `reference-project/NovaMusic/app/src/main/java/com/mynora/novamusic/data/catalog/PlatformDiscovery.kt`：
  `detailPage`、`neteaseDetailPage`、`kugouCollectionDetailPage`、
  `decodeKugouGcid` 和公开协议签名。
- `reference-project/lx-music-mobile/src/utils/musicSdk/kg/songList.js`：
  collection 曲目接口参数；旧版 special 信息接口还原 collection 标识。
- 不修改参考项目，不将其作为运行时依赖。QQ 榜单通过受控公开请求额外验证：
  `begin` 不推进结果，`offset` 可以推进结果。

## 实现

- 详情页距底部 320 像素自动续页，内容不足视口时继续补页；
  保留手动加载更多和失败重试。切换详情 ID 时回到顶部。
- 数量区显示“已加载 X 首，共 Y 首”；总数未知时只展示已加载数量。
  移除播放按钮上的已加载数量，避免把第一页数量当作整单总数。
- 酷我歌单优先按平台总数判断结束，总数缺失才回退原始条数。
- 酷狗数字 special ID 查询公开元数据并取得 collection ID，
  `gcid_` 标识先解码；使用签名的 `special/song_v2` 按页取歌。
  元数据和曲目均经过既有缓存、调度、取消和 deadline 通道。
  歌单专用请求头由独立 transport 提供，不影响搜索与评论。
- 酷狗曲目映射兼容只有 `filename` 的返回，按首个 ` - ` 拆分艺人与歌名，
  保留歌名内其余分隔符，避免有效歌曲全部映射失败。
- QQ 榜单使用 `offset=(page-1)*pageSize` 与 `num=pageSize`，
  不再固定取 300 首后本地分页。平台总数用于判断末页。
- 咪咕榜单请求 `needAll=1`，有 `contentsCount` 时校验完整性后本地分页。
- 酷狗与 QQ 对当前页原始条数校验，截断返回可重试错误；
  通用详情控制器拒绝尚未结束的异常空页，保留已成功页及歌曲。
  已有重复页指纹检测、重复点击合并和迟到结果丢弃继续生效。

## 验证

以下命令在 `mobile/` 执行：

```sh
flutter test test/features/catalog test/data/catalog test/domain/models/platform_page_rules_test.dart test/data/repositories/music_catalog_repository_impl_test.dart test/domain/services/music_platform_registry_test.dart
flutter build apk --debug --no-pub
```

- 134 项相关测试全部通过。
- 新增/更新覆盖：320 像素窄屏数量展示、自动续页、超高视口补页、
  最后一页停止、失败保留与原页重试、页面销毁取消、迟到结果、
  异常空页、酷我短页总数判据、酷狗 gcid 与文件名字段、
  截断校验、QQ 超过原 300 首上限的分页、咪咕完整性检查。
- 对本次变更代码和测试执行定向 `dart analyze`，无问题。
- `git diff --check` 通过。
- Debug APK 构建成功；构建提示既有 record_android KGP 兼容性警告。
- 仓库外临时测试使用实际 Dart 适配器和公开 HTTP 接口逐页读取：
  酷狗歌单 158/158（2 页）、酷狗榜单 500/500（5 页）、
  QQ 榜单 300/300（3 页）、咪咕榜单 50/50（1 页）。
  四组均无曲目映射警告；在线测试每页 100 首，无账号凭据，
  原始响应未保存到仓库。此临时测试验证协议与映射，不代替真机缓存链路验证。

## 边界

- 未安装到真机，未做真机滚动视觉验收；不声称所有公开歌单均已全量实测。
- 平台权限、删除/下架、结构变化仍可能导致缺项或失败，保留明确警告。
- 网易已有 trackIds 补查链路不改动；酷我及网易本轮未全量在线抽查。
- 原有“播放全部”业务占位未扩展；不交付 NovaMusic 的批量播放、
  批量保存、批量下载补齐流程，不推进其依赖任务。
- 不提交、不推送、不覆盖并行修改，不改变原型。
