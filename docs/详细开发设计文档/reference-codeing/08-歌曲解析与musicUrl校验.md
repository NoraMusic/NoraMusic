# 歌曲解析与 musicUrl 校验

## 1. Resolver 顺序

```text
1. 有效本地文件
2. 已完成下载资产
3. 完整音频缓存
4. 未过期 URL 缓存
5. 当前激活 LX 脚本
6. P2 且开关打开时执行一次跨平台切源
```

URL 缓存不是离线音频。完整音频缓存也不会自动进入下载列表。

## 2. URL 缓存 key

```text
sourceCode
remoteSongId
requestedQuality
actualQuality
scriptId
scriptVersion
scriptSha256
resourceVersion
```

切换脚本、脚本 hash 改变、平台 payload 改变或 URL 过期时，只失效对应资源，不删除 Track、收藏、歌单和播放历史。

## 3. ResolveResult

```text
PlayableResource {
  originalTrackKey
  resolvedTrackKey
  uri
  quality
  expiresAt
  resolverScriptId
  resolverScriptVersion
  resolverScriptHash
  provenance
}
```

自动切源成功时，`originalTrackKey` 保留用户选择的歌曲，`resolvedTrackKey` 表示实际解析歌曲。收藏、歌单和房间队列仍保存原身份。

## 4. 错误分类

| 结果 | 是否自动切源 |
| --- | --- |
| 明确无歌曲 | 可以，检查全局开关 |
| 明确无请求质量资源 | 可以，检查全局开关 |
| 网络超时 | 不可以 |
| 429/冷却 | 不可以 |
| 401/403/验证码 | 不可以 |
| schema 变化 | 不可以 |
| LX 进程崩溃/死循环 | 不可以 |
| 用户取消/切歌 | 不可以 |

## 5. 伪代码

```dart
Future<PlayableResource> resolve(Track track, ResolveOptions options) async {
  final local = await localAssets.findPlayable(track);
  if (local != null) return local;

  final cachedUrl = await urlCache.find(track, options.quality);
  if (cachedUrl != null) return cachedUrl;

  final payload = await catalog.ensurePayloadByStableId(track.key);
  final envelope = await lxRuntime.musicUrl(
    source: track.key.sourceCode,
    quality: options.quality,
    musicInfo: payload,
  );
  return validateAndCreatePlayableResource(track, envelope);
}
```

该片段是改写示例，真实实现必须增加 generation、deadline、来源能力、取消和自动切源协调。
