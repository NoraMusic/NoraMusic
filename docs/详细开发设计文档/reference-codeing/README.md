# reference-codeing 参考实现迁移资料

本目录用于在删除 `reference-project/` 后继续保留实现所需的关键行为、字段映射和协议边界。

这里不是运行时依赖，也不是参考项目的完整副本。所有示例均为 NoraMusic 设计中的改写伪代码或短片段，生产实现必须使用 Flutter/Dart、Riverpod、Drift、Dio 和 Android 原生桥接。

## 阅读顺序

1. `01-来源与许可证说明.md`
2. `02-酷我搜索与详情.md`
3. `03-网易云搜索与详情.md`
4. `04-咪咕搜索与详情.md`
5. `05-多平台策略与分页映射.md`
6. `06-LX音源脚本协议.md`
7. `07-LX运行时与HTTP桥.md`
8. `08-歌曲解析与musicUrl校验.md`
9. `09-缓存、取消与generation.md`
10. `10-参考代码删除检查表.md`

## 资料边界

- 目录数据由客户端平台策略获取，不经过 NoraMusic Go 后端。
- 音频 URL 由用户导入并激活的 LX 音源解析，不把目录接口当作音频接口。
- 平台 API 只作为本地源码快照观察，不承诺长期可用。
- 参考端点发生变化时，先更新平台适配器和 fixture，再修改领域模型。
- 不复制账号、Token、Cookie、签名密钥、私有接口或压缩后的第三方实现。
- 不把参考项目的 React Native、Compose、Media3、Electron 和桌面 IPC 作为 NoraMusic 技术基线。

## 最小实现链路

```text
搜索输入
  -> MusicCatalogRepository
  -> MusicPlatformRegistry
  -> MusicPlatformStrategy
  -> PlatformCacheRepository
  -> PlatformRequestScheduler
  -> 平台响应 DTO
  -> Track + ProviderPayload

点击播放
  -> TrackResolver
  -> 本地文件/下载资产/完整音频缓存
  -> active SourceRecord
  -> LX musicUrl
  -> PlayableResource
  -> just_audio + audio_service
```
