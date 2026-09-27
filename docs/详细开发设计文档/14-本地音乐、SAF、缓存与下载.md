# 14 本地音乐、SAF、缓存与下载

本章增强属于 P2，均在客户端完成，不需要 NoraMusic 云账号或服务器。P1 音源文件选择/读取是 `13` 的最小能力，不等待本章目录扫描落地。在线播放及下载仍依赖可用音源/网络，不承诺任意平台歌曲都能保存。

## 1. SAF 授权

Android 目录访问流程：

1. 调用系统目录选择器。
2. 获取 tree URI。
3. 请求持久化读权限，必要时请求写权限。
4. 写入 `local_roots`。
5. 返回应用后重新检查权限。
6. 开始扫描。

URI 必须持久化，不能只保存一次选择时的临时路径。权限丢失进入 `PermissionRequired`，不显示空目录误导用户。

## 2. 本地扫描

扫描状态：

```text
Idle
RequestingPermission
Scanning
Indexing
Completed
PartialFailure
Failed
Cancelled
```

扫描流程：

```text
LocalRoot
  -> Android bridge enumerate documents
  -> filter audio MIME/extensions
  -> read tags
  -> generate local media ID
  -> upsert local_media
  -> mark missing items
```

扫描支持取消；页面离开不应自动取消应用级扫描，除非用户显式停止。

## 3. 本地媒体身份

本地歌曲使用：

```text
SongKey(sourceCode=local, remoteSongId=contentHashOrDocumentId)
```

文件路径、显示名称和标签变化不能随意生成新的身份。优先使用稳定 document URI；URI 失效时通过内容 hash 尝试恢复。

## 4. 标签读取和编辑

P2 读取：

- 标题。
- 艺术家。
- 专辑。
- 时长。
- 封面。
- 编号。

标签编辑必须：

- 获得文件写权限。
- 写入临时文件或安全原子操作。
- 成功后重新读取标签。
- 失败不更新数据库为成功。

## 5. 音频缓存

缓存 key 至少包含：

```text
sourceCode + remoteSongId + quality + resourceVersion
```

这里是**实际音频字节**缓存，resourceVersion 应含资产校验身份。URL 缓存另使用 `06` 的 SongKey + 请求/实际音质 + scriptId/version/hash，不能把二者共用命名空间或以 URL 命中宣称离线可播。

完整性状态：

- `unverified`
- `validating`
- `complete`
- `incomplete`
- `corrupted`
- `missing`

`complete` 只表示通过完整性证明的可复用文件，不表示用户已经下载。缓存清理只删除可重新获取的资源，不删除下载资产、本地文件和用户歌单。

缓存不存在是查询结果 absent，不是完整性枚举；写入进度属于 writer/task 状态。P1 只要求 URL 缓存和本地资源接口，音频文件缓存与完整性验证在本章 P2 实施，不能用播放器内部未知完整性的临时文件冒充完整资产。

## 6. 下载状态机

```text
queued -> preparing -> 已有有效下载资产 -> completed
                    -> validatingCache -> complete -> transferringCache
                                       -> 不可复用 -> downloading
transferringCache / downloading -> finalizing -> completed
可暂停阶段 -> paused -> queued（恢复同一任务）
任一提交前阶段 -> failed / cancelled
failed -> queued（用户重试同一任务）
```

规则：

- `queued` 只能由用户明确点击单曲下载、批量下载，或恢复数据库里已经存在的用户任务产生。播放、预加载、缓存完成和缓存扫描不能新建任务/资产；启动只恢复已有用户任务，包括其未完成的资产登记。
- 任务 ID 独立于歌曲 ID。
- 同一歌曲同一质量已有完成资产时，重复下载是幂等成功。
- 下载前检查目录权限和磁盘空间。
- 使用临时文件；同文件系统可原子移动，跨 SAF 复制后校验和资产登记，见 `06` 的恢复补偿。
- 记录 bytesWritten 和 totalBytes。
- 进程被杀后根据临时文件恢复或清理。

## 7. 断点续传

如果同一资源版本支持 Range：

1. 读取已持久化的覆盖区间，不把稀疏文件大小当作已传输字节数。
2. 连续前缀可用 `Range: bytes={size}-`；有缺口时按缺失区间请求，带可信强验证器的 If-Range。
3. 校验 206、资源验证器、Content-Range 起止/总长和真实响应字节数。
4. 响应 200 或版本改变时不能追加旧文件，改用新的临时文件全量下载；416 也不能直接当完成，须验证整个文件与完成证据。

续传先校验 ETag/Last-Modified、Content-Range 起点、总长度及实际音质。换脚本/重解析 URL 不保证相同字节；不匹配则新建临时下载，不能把两个版本拼接。删除旧临时文件前明确状态更新和失败恢复。403/410 使解析缓存失效，重新解析一次；无可用脚本进入 preparing failed 并提供配置入口，不请求云。

网络切换、超时和进程重启不得把任务标记为完成。

## 8. 文件命名

文件名使用：

```text
{trackNumber?} - {artist} - {title}.{extension}
```

需要清理非法字符、控制长度、处理同名冲突。最终文件名不是身份，资产表使用 `assetId` 和 URI。

## 9. 下载目录和空间

- 目录由用户选择或使用应用私有目录。
- 显示总空间、可用空间和预计大小。
- 空间不足进入 `StorageError`，不创建失败空文件。
- 清理提供缓存、失败临时文件、已完成下载三种范围。

## 10. 下载与播放器

播放器解析资源时优先使用已完成下载资产；下载失败不影响远端在线播放。删除下载资产不删除播放历史和收藏。

## 11. Android 生命周期

后台下载根据 Android 版本和通知权限选择 WorkManager/前台服务等实现，具体实现放在 infrastructure，不从页面直接启动原生任务。

## 12. 下载数据流和无服务器测试

```text
DownloadUseCase -> 本地任务表 -> TrackResolver（本地目录/用户音源）
 -> MediaTransferClient -> 临时文件 -> 校验/finalizing
 -> download_assets + completed -> Drift Stream
```

云服务不存下载任务、不代用户获取音频。不把云 bearer header 带到媒体 CDN。下载后即使脚本停用或服务器配置删除，只要文件可读仍可播。

必测：无云正常下载；断网等待/恢复；无源提示音源而非云；URL 过期和 Range 200/206/416；空间不足；SAF 撤权；finalizing 时进程被杀；completed 文件外部删除；只有 URL 缓存不显示离线可用。取消下载清临时文件不删其它下载资产。

## 13. 完整音频缓存提升为下载资产

### 13.1 唯一触发条件

缓存提升不是缓存清理的副作用，也不是播放器的“顺手保存”。只有以下用户事件可以创建下载任务：

```text
单曲详情 -> 点击下载
歌单/专辑 -> 勾选歌曲 -> 点击批量下载
下载管理 -> 恢复已经存在的用户任务
```

其中“恢复”只能调度已有 operationId，不能新建任务或改写最初 trigger。以下事件永远不能凭缓存文件自动创建 `download_tasks` 或 `download_assets`：

- 播放开始或播放完成。
- 播放器预加载下一首。
- 音频缓存写入完成。
- 应用启动时扫描缓存。
- 页面打开或重新进入下载页面。
- 自动切源成功。

批量下载要在用户确认后为每个歌曲生成独立 `operationId`；同一批次可有 `batchId`，但不能用批次 ID 替代单曲任务 ID。重复点击同一歌曲/质量时复用已有进行中任务或返回已有完成资产，不发起第二个传输。

### 13.2 固定流程

```text
用户点击下载
  -> 创建 userSingle/userBatch 任务
  -> 查询同质量已完成下载资产
  -> 查询同 SongKey/资源版本的音频缓存
  -> 验证完整性
  -> 缓存提升：移动或复制
  -> 验证目标文件
  -> 事务登记 download_assets
  -> 按 MetadataPolicy 补全元数据
```

请求的质量必须与缓存的 `actualQuality` 一致。低质量缓存不能静默冒充高质量下载；用户选择“允许降质”时也必须先产生明确的实际质量确认，并把实际质量写入资产和界面。

播放资源、缓存资产和下载资产使用三个命名空间：

| 类型 | 是否出现在下载列表 | 普通缓存清理 | 典型来源 |
| --- | --- | --- | --- |
| `audio_file` | 否 | 可清理 | 播放/预加载 |
| `download_asset` | 是 | 不清理 | 用户下载或缓存提升 |
| `local_file` | 按本地音乐展示 | 不清理 | SAF/MediaStore |

提升完成后，`TrackResolver` 必须通过 `download_assets.local_uri` 找到新路径，不得继续引用旧缓存 URI。

## 14. 缓存完整性证明

`AudioCacheAsset.integrity=complete` 必须同时满足：

1. `TransferCompletionEvidence` 存在，记录传输 ID、响应状态、资源版本/验证器和完成时间。
2. `coveredRanges` 的区间并集覆盖 `[0, L)` 全部字节，没有缺口，不能用重叠区间长度累加伪造覆盖。L 优先为 expectedByteLength；长度未知时只有通过下述可信 EOF 验证才可取 recordedLength。
3. 文件实际字节数等于预期字节数；如果服务器没有总长度，必须有平台/传输协议提供的可信 EOF 完成证据。
4. 本次文件大小/hash 与成功传输时已持久化的 recordedLength/recordedChecksum 一致；存在上游预期 checksum 时还必须匹配。不能先对待提升文件新算 hash，再把同一个值写成证据来“验证”自己。
5. 完整遍历容器结构、检查音轨和末端帧，必要时无声解码检查截断；仅成功读头部不足。已知整曲时长时拒绝明显短于声明值的文件，默认容差为 max(2 秒, 声明时长的 1%)。平台标记试听片段时无论传输是否完整都不能按整曲保存；无可信时长且无法排除已知试听资源时不作整曲完整承诺。
6. `verifiedAt` 和验证器版本已持久化。

以下情况只能是 `unverified` 或 `incomplete`：

- 旧版本缓存没有传输记录。
- 只有一个文件路径或“下载进度 100%”标记。
- 只有流媒体分片、预加载片段或未知结束位置。
- 播放器只成功打开了开头。
- 文件被外部修改但未重新验证。

校验失败后：

- `corrupted`：checksum、容器或音轨明确损坏，不复用。
- `incomplete`：缺字节且同资源版本支持 Range，可继续补齐。
- `unverified`：无法证明完整，重新下载或重新获取可信传输证据。
- `missing`：数据库有记录但文件不存在。

不能把多个不同 URL、不同脚本版本或不同资源版本的片段拼成“完整文件”。只有同一 `resourceVersion`、同一实际质量，并且服务端明确支持安全 Range 续传时，才允许补齐。

长度未知时，可信 EOF 必须来自无传输异常的明确协议结束边界，并结合可靠整曲声明/校验信息；连接关闭、播放器 EOF 或超时不是完成证据。不能满足者保持 unverified。可控测试必须包含“完整下载了 30 秒试听片段”，证明 HTTP 成功不等于整曲完整。证明只覆盖应用可验证的传输与容器完整性，不声称能识别所有上游错误标注。

## 15. 移动、复制和崩溃恢复

缓存提升使用 `download_transfers` 持久化阶段：

```text
created
 -> validatingCache
 -> moving | copying | downloading
 -> targetValidating
 -> databaseCommitting
 -> sourceCleanupPending
 -> completed
```

- 同一文件系统、源文件未被占用时，使用可恢复的原子移动；移动前记录源和目标，崩溃后按目标校验结果决定补登记或回滚。
- 跨文件系统、SAF 或源文件有播放租约时，复制到目标临时 URI，校验目标后再提交数据库；数据库提交成功且播放租约归零后才能删除源。
- 复制/网络目标校验失败时删除临时目标，保留原始缓存；移动后源不存在时必须先回滚移动或保留目标为可恢复唯一副本，不能删除唯一音频。
- SAF 写权限撤销、空间不足、文件被占用、用户取消和进程终止都必须留下可恢复 phase。
- 用户取消只取消本次 operationId。提交前持久化 cancelRequested，停止工作并恢复有效源；目标若是唯一副本必须先恢复/保留再清理。数据库资产已提交是线性化点，此后取消返回“文件已保存”，删除须另走用户删除命令，不能追溯取消已完成保存。
- 播放租约由 `PlaybackController` 获取/释放，页面销毁不直接删除缓存。

启动恢复扫描必须只处理数据库已有的用户任务和 transfer journal，不根据缓存文件自动创建下载任务。只有确认无 journal、无租约且不是有效音频唯一副本的临时目标才可清理。原任务未取消、目标有效时幂等补登记；已取消任务优先回滚或保留原缓存，不擅自变下载成功。

文件名使用 operationId 的私有暂存名，最终冲突分配新名字，不能覆盖其它资产。移动前提交意图日志并落盘；可用时对文件及目录执行同步，跨 SAF 不假设原子 rename。DB 提交使用唯一 task_id/operationId 保证恰好一个资产，提交失败恢复原路径或把目标登记为可恢复缓存位置。转移期间持有资产互斥锁；播放器可读租约允许走复制，禁止并发清理和覆写。

## 16. 元数据补全策略

当前主动下载路径先使用独立的 `DownloadRules`（文件名模板、基础信息/封面/歌词标签、独立 LRC），标签三项延续已展示设置的默认开启；仅在保存音频后处理，失败显示标签待处理而不重下音频。本节下述 `MetadataPolicy` 默认值属于尚未完整交付的 P2 补全流程，不覆盖当前用户下载规则。

```text
MetadataPolicy {
  enabled: true
  requiredFields: title, artists, album, duration, cover, sourceIdentity
  allowNetworkEnrichment: true
  writeAudioTags: false
  maxAttempts: 2
}
```

补全顺序：

1. 当前 `Track`。
2. `providerPayload`。
3. 仍在随机新鲜期限内有效的目录详情缓存。
4. 只按 `resolvedTrackKey` 向实际平台补查详情。
5. 复用已有封面缓存；不为补元数据重复下载音频。

平台没有提供的字段保持缺失，不凭标题伪造专辑、封面或艺人。音频状态和元数据状态独立：

```text
audio=complete, metadata=pending/enriching/partial/failed
```

页面文案为“文件已保存，元数据待补全”，重试只执行元数据 UseCase。`writeAudioTags=true` 时先写临时副本、重新读取标签并计算最终 checksum，成功后原子替换；失败不改写原文件，也不把元数据标记为成功。

同文件系统无播放租约时才采用原子替换；SAF/占用场景先写新文档并完整校验，事务切换资产 URI/checksum，再延迟删除旧文件。最终标签时长以实际音轨为准，不能把原平台时长写到切源后的文件。maxAttempts=2 表示一轮补全总尝试次数，重试预算与调度器共享，不叠乘；需要用户输入的权限/配置错误不自动重试。

## 17. 本章强制验收

- 播放和预加载完成后下载列表没有新增任务。
- 用户点击下载，命中同音质且有完整证据的缓存时，音频网络传输次数为 0。
- 文件存在但无完整证据、被截断、checksum 不符或只有 URL 缓存时，不能提升。
- 低音质缓存不会静默变成高音质下载。
- 同文件系统移动、跨文件系统复制、SAF、播放占用、空间不足、权限撤销和进程崩溃均不会丢失源音频。
- 元数据失败可单独重试，不重复下载音频。
- 普通缓存清理不删除下载资产；下载资产删除不删除 Track、收藏和历史。
