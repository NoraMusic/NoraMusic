# 缓存、取消与 generation

## 1. 非音频缓存

每次 200 或 304 成功时：

```text
baseTtlSeconds = secureRandomInteger(1800, 3600)
expiresAt = now + min(baseTtlSeconds, upstreamAllowedLifetime)
```

`expiresAt` 写入 `cache_entries`。读取不会写数据库，也不会改变新鲜度。

缓存记录必须包含：

```text
cacheKey
platformCode
adapterVersion
resourceType
fetchedAt
lastValidatedAt
expiresAt
etag
lastModified
cacheControl
varyFingerprint
```

## 2. single-flight

同一规范化 cache key 只允许一个刷新任务：

```text
first caller -> create refresh future
other callers -> await same future
one result -> all subscribers
```

页面销毁只取消自己的订阅。没有订阅者且底层请求仍可取消时，才取消共享任务。

## 3. generation

至少使用：

```text
searchGeneration
runtimeGeneration
playbackGeneration
resolutionGeneration
serverGeneration
```

回包写入状态前必须检查对应 generation。旧请求即使成功，也不能覆盖新 query、新歌、新脚本或新服务器。

## 4. 自动切源

```text
当前平台明确 no-resource
  -> 检查 autoSourceSwitchEnabled
  -> 查询有效 match cache
  -> kw -> kg -> tx -> wy -> mg
  -> 每个平台第一页最多 20 个候选
  -> 严格标题和艺人集合匹配
  -> 当前激活脚本解析
```

一次操作每个平台只尝试一轮，不递归加载全部分页，不自动激活新脚本。

## 5. 下载和缓存提升

播放、预加载、缓存扫描和缓存写入完成都不能创建下载任务。只有用户明确点击下载，才可以：

```text
用户下载
  -> 查询同质量完整缓存
  -> 完整性验证
  -> 移动/复制
  -> 校验目标
  -> 登记 download_asset
  -> 元数据补全
```
