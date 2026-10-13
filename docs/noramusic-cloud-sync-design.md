# NoraMusic 云同步重设计开发设计文档

> 文档用途：本文件是客户端和服务端的实现依据。初级开发可以按“实施任务”顺序开发，每个任务完成后按照对应验收项自测。本文只描述设计，不包含代码实现。

## 1. 需求结果

### 1.1 用户最终看到的功能

入口固定为：`我的 → 用户 → 云同步`。

页面只负责同步，不再显示云歌单编辑、分享链接、备份导入导出、云备份列表等旧内容。

页面需要显示：

| 区域 | 内容 |
| --- | --- |
| 同步开关 | “开启同步”，默认开启 |
| 连接状态 | 未配置服务器、未登录、等待同步、同步中、已同步、同步失败 |
| 队列数量 | 待同步内容数量、待上传听歌事件数量 |
| 最近同步 | 最后一次成功同步时间 |
| 操作 | 立即同步、清除云端听歌习惯、退出同步并保留本地数据 |
| 说明 | 同步什么、不上传什么、关闭同步后的行为 |

### 1.2 已确定的产品规则

1. 同步开关默认开启。
2. 没有服务器或没有登录时，开关仍然保持开启；数据只写本地队列。
3. 关闭同步只暂停上传，不暂停本地数据和听歌事件记录。
4. 再次开启同步后，关闭期间产生的数据全部补传。
5. 同步内容包括收藏、关注、歌单、最近播放、用户级设置和听歌行为。
6. 搜索原文、密码、令牌、本地文件、播放 URL、音源脚本不上传。
7. 采用字段级合并，删除优先。
8. 行为明细保留 180 天，之后保留聚合结果。
9. 客户端备份功能下线；服务器运维仍需自行配置数据库和数据目录备份。
10. 分享功能整体下线，和“一起听”房间邀请使用的系统分享能力无关；一起听的分享保持现状。

## 2. 当前代码地图

开发前先阅读以下文件，不要在页面里直接访问数据库或网络：

### 2.1 Flutter 客户端

| 文件 | 当前职责 | 本次职责变化 |
| --- | --- | --- |
| `mobile/lib/features/cloud/presentation/cloud_pages.dart` | 账号、服务器、云歌单、备份、更新、诊断页面 | 将 `CloudSection.playlists` 改成同步管理页；旧歌单和备份 widget 不再挂到路由 |
| `mobile/lib/data/cloud/cloud_repository.dart` | 会话、云歌单、旧 `/api/v1/sync` | 保留 v1 兼容；新增 v2 批量同步、摘要和清除习惯方法 |
| `mobile/lib/data/cloud/cloud_store.dart` | `documents(bucket,id,value)` 本地云数据 | schema 升级，增加同步偏好、outbox、事件、游标、冲突和墓碑表 |
| `mobile/lib/data/cloud/backup_repository.dart` | 本地/云备份导入导出 | 新页面不再引用；待确认无旧客户端兼容要求后删除 |
| `mobile/lib/features/library/application/library_persistence.dart` | 收藏、歌单、设置、主题、播放数据持久化 | 作为同步快照来源，不直接调用网络 |
| `mobile/lib/features/library/application/listening_history.dart` | 播放时长、次数、最近播放 | 保持本地统计，同时写入同步事件队列 |
| `mobile/lib/features/player/presentation/player_notifier.dart` | 播放生命周期、收藏和队列 | 在业务事件发生点调用同步事件记录器 |
| `mobile/lib/routing/app_router.dart` | 路由 | 移除 `/backup`；`/account/sync` 指向新同步页面 |
| `mobile/lib/features/settings/presentation/settings_page.dart` | 设置入口 | “备份与同步”改成“同步” |
| `mobile/lib/features/settings/presentation/settings_search_page.dart` | 设置搜索索引 | 移除“备份、恢复、导出、导入”关键词 |

### 2.2 Go 服务端

| 文件 | 当前职责 | 本次职责变化 |
| --- | --- | --- |
| `backend/internal/server/server.go` | v1 路由、鉴权、中间件 | 增加 `/api/v2/sync/*`；旧备份/分享路由进入下线阶段 |
| `backend/internal/server/sync.go` | 云歌单 v1 同步和游标 | 保留旧客户端兼容；不要直接改成 v2 数据格式 |
| `backend/internal/server/backups.go` | 备份上传、下载、删除 | 新版本停止注册路由，并提供数据清理迁移 |
| `backend/internal/storage/migrations/*.sql` | 按文件名排序执行迁移 | 增加同步实体、事件、设备、墓碑、冲突和分享/备份清理迁移 |
| `backend/internal/storage/storage.go` | 数据库连接和同步变更保留任务 | 增加事件明细清理、每日聚合任务 |

## 3. 同步数据模型

### 3.1 数据分类

客户端把数据分为三类，不能混在一个 payload 中：

1. **状态实体**：当前应该是什么状态，例如收藏集合、设置、歌单。
2. **状态操作**：从旧状态变为新状态的操作，用于离线队列和重放。
3. **行为事件**：只追加、不修改的听歌行为，用于未来推荐。

### 3.2 状态实体类型

`entity_type` 取值固定为：

| 类型 | `entity_id` | payload 内容 |
| --- | --- | --- |
| `favorite` | 歌曲 key | `present`、歌曲快照、更新时间 |
| `followed_artist` | 歌手稳定 key | `present`、名称、更新时间 |
| `saved_collection` | 平台和合集 key | `present`、名称、更新时间 |
| `playlist` | 歌单 ID | 标题、描述、条目、版本、更新时间 |
| `recent_track` | 歌曲 key | 歌曲快照、最后播放时间 |
| `user_settings` | 固定值 `default` | 用户级设置白名单 |
| `playback_session` | 本机生成并持久化的设备 UUID | 有序队列公开快照、当前歌曲 key、播放模式、更新时间、设备 UUID |

播放恢复采用「各设备恢复各自记录，云端分别保存备份」：本机的 `playback-session` 文档在队列、当前歌曲或播放模式变化时立即写入，退到后台时再保存一次，不依赖系统一定发出退出通知。启动先恢复本机记录为暂停状态；仅当本机无记录时读取同账号、同设备 UUID 的云备份。远端结果返回时若用户已经操作播放器，则放弃恢复。其他设备的记录不覆盖本机队列，也不触发播放。

设置 → 播放 →「打开软件自动播放」默认关闭，仅保存在本机，不属于 `user_settings` 同步白名单。开启后只在进程冷启动时从上次歌曲开头播放，保留原队列顺序和播放模式；随机模式也先播放上次歌曲，后续切歌再随机。回到前台不会再次自动播放。一起听会话不覆盖个人恢复记录，启动不会自动加入房间。

设备备份通过 v2 `playback_session` 实体上传，复用服务端按账号、实体类型、实体 ID 隔离的存储。待确认操作与确认摘要另按服务器、账号、设备分区保存，网络重试复用同一操作 ID。关闭同步或未登录时仍保留本机记录；下次联网、登录、回到前台或手动同步时重试。云备份只包含可公开的曲目快照，过滤本地文件和演示歌曲，不上传平台私有载荷与播放地址。设备 UUID 属于当前安装的数据，清除应用数据后不尝试认领其他安装的备份。

不允许把 `localPath`、`playableUrl`、`headers`、`providerPayload`、`scriptCode`、`token` 等字段放进任何状态 payload。

### 3.3 客户端本地表

`CloudStore` schema 从 1 升到 2。表名和字段如下：

#### `sync_preferences`

| 字段 | 类型 | 规则 |
| --- | --- | --- |
| `id` | INTEGER | 固定为 1，主键 |
| `enabled` | INTEGER | 0/1，默认 1 |
| `updated_at` | INTEGER | UTC 毫秒 |

#### `sync_outbox`

| 字段 | 类型 | 规则 |
| --- | --- | --- |
| `operation_id` | TEXT | UUID，主键，重试保持不变 |
| `entity_type` | TEXT | 上述固定类型 |
| `entity_id` | TEXT | 最长 128 |
| `operation` | TEXT | `upsert` 或 `delete` |
| `payload` | TEXT | JSON，最大 512 KB |
| `created_at` | INTEGER | 本地创建时间 |
| `attempt_count` | INTEGER | 默认 0 |
| `next_retry_at` | INTEGER | UTC 毫秒，默认 0 |

#### `sync_events`

| 字段 | 类型 | 规则 |
| --- | --- | --- |
| `event_id` | TEXT | UUID，主键，重试保持不变 |
| `event_type` | TEXT | 事件白名单 |
| `track_key` | TEXT | 最长 256 |
| `track_snapshot` | TEXT | 只允许公开歌曲字段 |
| `occurred_at` | TEXT | UTC ISO-8601 |
| `duration_ms` | INTEGER | 大于等于 0 |
| `completion_ratio` | REAL | 0 到 1 |
| `source_platform` | TEXT | 可空，平台 code |
| `device_id` | TEXT | 随机持久化 ID |
| `uploaded` | INTEGER | 0/1，默认 0 |

#### 其他表

- `sync_cursor(id=1,value,updated_at)`：保存服务端增量游标。
- `sync_tombstones(operation_id,entity_type,entity_id,deleted_at)`：保存本地删除标记。
- `sync_conflicts(operation_id,entity_id,payload,created_at)`：保存无法自动合并的冲突。

### 3.4 服务端表

增加一份数据库迁移，例如 `0006_sync_v2.sql`，包含：

#### `sync_entities`

- `user_id`、`entity_type`、`entity_id` 组成唯一键。
- `version` 使用服务端递增整数。
- `payload_json` 保存当前状态。
- `deleted_at` 可空。
- `updated_at` 使用服务端 UTC 毫秒。

#### `sync_events`

- 主键为 `(user_id,event_id)`。
- 保存 `event_type`、`track_key`、`track_snapshot_json`、`occurred_at`、`duration_ms`、`completion_ratio`、`source_platform`、`device_id`。
- 建立 `(user_id,occurred_at)` 索引。

#### `sync_daily_aggregates`

- 主键为用户、日期、歌曲 key、歌手 key、来源平台的组合。
- 保存播放次数、收听毫秒数、完成次数、跳过次数。

#### `sync_devices`

- `user_id`、`device_id` 唯一。
- 保存 `cursor`、`client_schema_version`、`last_seen_at`。

#### `sync_tombstones`

- 保存实体删除版本和删除时间。
- 清理前必须保证所有已知设备游标已经超过删除版本，或墓碑已保存至少 30 天。

不要删除现有 `sync_changes` 和 `sync_cursors`，它们仍服务于 v1 客户端。

## 4. 客户端组件设计

### 4.1 Provider 和服务边界

新增同步业务层，例如：

- `SyncSettings`：开关、状态、队列数量、错误、最近成功时间。
- `SyncNotifier`：读取本地状态、切换开关、刷新数量、触发同步。
- `SyncQueueStore`：只负责 `CloudStore` 的表读写。
- `SyncCoordinator`：负责批量组包、请求、确认、游标和重试。
- `SyncPayloadSanitizer`：在上传前白名单校验字段。

页面只能调用 `SyncNotifier`，不能直接访问 `CloudRepository`、`CloudStore` 或 `LibraryPersistence`。

### 4.2 `SyncNotifier` 状态

状态至少包含：

```text
enabled: bool
status: disconnected | waiting_login | waiting_network | syncing | synced | failed
pendingOperations: int
pendingEvents: int
lastSyncedAt: DateTime?
lastErrorCode: String?
isBusy: bool
```

状态转换规则：

```text
初始 -> waiting_login / waiting_network / synced
synced -> syncing（用户点击、前台恢复、网络恢复）
syncing -> synced（批次全部成功）
syncing -> failed（可重试错误或业务错误）
failed -> syncing（重试条件满足）
任意状态 -> waiting_login（退出登录）
任意状态 -> waiting_network（服务器不可达）
```

错误不能改变 `enabled`；只有用户主动切换开关才能改变 `enabled`。

### 4.3 开关行为

- 首次读取不到记录时写入 `enabled=1`。
- 用户关闭开关：写本地后立即刷新页面，不删除 outbox 和事件。
- 用户开启开关：写本地后立即触发一次同步；没有账号时只更新状态。
- 退出同步：等价于关闭开关并保留本地数据，不删除账号、不删除本地库。

### 4.4 行为事件记录点

| 事件 | 代码位置建议 | 触发条件 |
| --- | --- | --- |
| `play_started` | `player_notifier.dart` 音频真正进入可听状态 | 每个播放 generation 一次 |
| `completed` | 播放完成回调 | 同一 generation 一次 |
| `skipped` | 用户主动下一首前 | 只有已开始播放才记录 |
| `failed_skip` | 自动跳过播放错误时 | 仅记录自动跳过 |
| `favorite_added` | 收藏状态从 false 变 true | 写本地收藏成功后 |
| `favorite_removed` | 收藏状态从 true 变 false | 写本地收藏成功后 |
| `playlist_item_added` | 歌单条目写入成功后 | 保存操作成功后 |
| `playlist_item_removed` | 歌单条目删除成功后 | 删除操作成功后 |

播放时长继续由现有 `ListeningHistoryNotifier` 按 5 秒采样；同步事件只在播放状态变化时写入，避免每秒产生网络事件。

## 5. v2 HTTP 接口

所有 v2 接口都需要现有 Bearer 鉴权，统一响应仍使用当前 `{data, requestId, serverTime}` 信封。

### 5.1 获取摘要

`GET /api/v2/sync/summary`

响应示例：

```json
{
  "data": {
    "serverCursor": 128,
    "entityCount": 24,
    "habitEventCount": 563,
    "lastEventAt": "2026-10-06T01:20:00Z",
    "retentionDays": 180
  }
}
```

### 5.2 提交同步批次

`POST /api/v2/sync/batch`

请求示例：

```json
{
  "deviceId": "dev_随机值",
  "cursor": 120,
  "clientSchemaVersion": 1,
  "operations": [
    {
      "operationId": "op_uuid",
      "entityType": "favorite",
      "entityId": "wy:track:123",
      "operation": "upsert",
      "baseVersion": 4,
      "payload": {
        "present": true,
        "trackSnapshot": {
          "key": "wy:track:123",
          "title": "歌曲",
          "artists": ["歌手"],
          "album": "专辑",
          "durationMs": 240000
        },
        "updatedAt": "2026-10-06T01:20:00Z"
      }
    }
  ],
  "events": [
    {
      "eventId": "event_uuid",
      "eventType": "completed",
      "trackKey": "wy:track:123",
      "trackSnapshot": {
        "key": "wy:track:123",
        "title": "歌曲",
        "artists": ["歌手"],
        "album": "专辑",
        "durationMs": 240000
      },
      "occurredAt": "2026-10-06T01:20:00Z",
      "durationMs": 240000,
      "completionRatio": 1,
      "sourcePlatform": "wy",
      "deviceId": "dev_随机值"
    }
  ]
}
```

响应示例：

```json
{
  "data": {
    "ackedOperationIds": ["op_uuid"],
    "ackedEventIds": ["event_uuid"],
    "changes": [],
    "conflicts": [],
    "nextCursor": 121,
    "serverTime": "2026-10-06T01:20:02Z"
  }
}
```

限制：每批最多 100 个操作、500 个事件；单个操作最大 512 KB；单个事件最大 4 KB；响应最大 16 MB。

### 5.3 获取快照

`GET /api/v2/sync/snapshot`

用途：客户端收到 `SYNC_CURSOR_EXPIRED` 后重建本地镜像。

响应必须包含：`cursor`、所有未删除实体、服务端墓碑版本、服务端 schema 版本。

客户端收到快照后，不能直接删除本地 outbox；必须先保存 pending 操作，再合并快照。

### 5.4 清除习惯

`DELETE /api/v2/sync/habits`

服务端删除用户行为明细和聚合数据，保留收藏、歌单和设置。接口必须幂等，重复调用返回 204 或成功响应。

### 5.5 错误码

| HTTP | code | 客户端处理 |
| --- | --- | --- |
| 401 | `AUTH_EXPIRED` | 按现有逻辑刷新 token 后重试一次 |
| 409 | `SYNC_CURSOR_EXPIRED` | 拉快照、重放本地队列 |
| 409 | `SYNC_CONFLICT` | 写入本地冲突表，继续处理其他实体 |
| 413 | `SYNC_BATCH_TOO_LARGE` | 减小批次，不丢数据 |
| 429 | `RATE_LIMITED` | 使用服务端 Retry-After 或指数退避 |
| 5xx | `SERVICE_UNAVAILABLE` | 保留队列，等待自动重试 |
| 网络异常 | 无 HTTP 响应 | 状态改为 waiting_network |

## 6. 同步执行流程

### 6.1 普通同步

1. 检查 `enabled`；关闭时直接返回。
2. 检查服务器地址和登录状态；不满足时只刷新页面状态。
3. 从 `sync_outbox` 取最早的 100 个操作。
4. 从 `sync_events` 取最早的 500 个未上传事件。
5. 读取本地游标。
6. 通过 `CloudRepository` 发送 v2 batch。
7. 事务内处理响应：删除已确认 outbox、标记已确认事件、保存变更、保存冲突、更新游标。
8. 若返回数量达到批次上限，继续下一批。
9. 队列为空后写入 `lastSyncedAt`。

### 6.2 失败重试

重试间隔为 30 秒、2 分钟、10 分钟、1 小时，之后最多每 24 小时一次，并加入 0 到 20% 的随机抖动。

每次失败只更新 `attempt_count` 和 `next_retry_at`，不能删除 payload。应用启动、回到前台、网络恢复、用户点击“立即同步”都可以提前触发一次重试。

### 6.3 游标失效

1. 服务端返回 `SYNC_CURSOR_EXPIRED`。
2. 客户端暂停普通 batch。
3. 下载 v2 snapshot 到临时内存或临时文件。
4. 在本地事务中合并服务器实体和墓碑。
5. 保留并重放本地 pending 操作。
6. 写入新游标。
7. 恢复普通 batch。

### 6.4 服务器重启

服务端必须同时写入实体、变更记录、幂等记录和设备游标。服务器重启后客户端看到的是“等待网络”或“同步失败”，不会看到队列被清空。

## 7. 冲突合并规则

### 7.1 收藏、关注、合集

使用集合语义：

- 两台设备都新增：保留。
- 一台新增、一台没有操作：保留新增。
- 一台删除、一台更新：删除优先。
- 删除操作保留墓碑，防止旧设备再次上传旧状态。

### 7.2 歌单

- 歌单标题和描述：按最后修改的服务端逻辑时间。
- 条目：按稳定 `entryId` 合并；旧数据没有 entry ID 时使用 `trackKey` 生成稳定 ID。
- 同一歌曲重复添加：只保留一个条目。
- 排序：使用最后一次排序操作；无法判断时按设备 ID 做稳定排序。
- 删除歌单：写墓碑，删除优先。

### 7.3 设置

设置按字段保存，每个字段带 `updatedAt` 和 `deviceId`。服务端比较逻辑时间，时间相同时按 `deviceId` 字典序决定，确保多设备结果稳定。

## 8. 分享和备份下线

### 8.1 分享

本次下线的是云分享功能，不包括一起听房间使用的系统分享。

实施内容：

1. 移除云分享入口、链接列表和权限编辑 UI。
2. 停止注册云分享创建、读取、删除路由。
3. 旧接口返回 `FEATURE_REMOVED`。
4. 增加迁移清理 `shares` 表及关联过期数据。
5. 不把分享 URL、权限和访问记录加入同步 payload。

### 8.2 备份

实施内容：

1. 移除 `/backup` 客户端路由。
2. 移除同步页中的本地备份导出、导入、上传、下载和恢复控件。
3. 停止注册服务端备份上传、列表、下载、删除路由。
4. 清理已有备份文件和 `backups` 表数据。
5. `backup_repository.dart` 在确认没有旧客户端兼容要求后删除；若暂时保留，只能作为未引用的迁移兼容代码。

## 9. 数据迁移和发布顺序

### 9.1 客户端迁移

1. 打开 `CloudStore` schema 2，创建同步表。
2. 如果存在旧 `outbox:<partition>`，逐条转换为 `sync_outbox`。
3. 如果存在旧 `cursor`，写入 `sync_cursor`。
4. 云歌单旧镜像转换为 `playlist` 状态实体。
5. `sync_preferences` 不存在时写入开启状态。
6. 迁移失败时保留旧文档，不删除任何旧数据，并让页面显示迁移失败。

### 9.2 服务端迁移

1. 先发布只增加 v2 表和 v2 路由的服务端版本。
2. 再发布支持 v2 的客户端。
3. 观察 v2 同步成功率、失败码和事件数量。
4. 确认旧客户端比例低于发布门槛后，下线分享和备份路由。
5. 最后清理 `shares`、`backups` 文件和表。

禁止先删除 v1 表或 v1 路由，否则旧版本客户端会永久无法同步。

## 10. 页面验收清单

### 10.1 功能

- [ ] 新安装默认显示“开启同步”。
- [ ] 未登录时可以打开同步页，不出现异常或阻塞登录弹窗。
- [ ] 关闭同步后本地仍能收藏、改歌单和播放。
- [ ] 再次开启后显示待同步数量并触发同步。
- [ ] 服务器中断时显示等待网络，队列数量不归零。
- [ ] 立即同步在未登录时不发起网络请求。
- [ ] 清除云端习惯不删除收藏和歌单。
- [ ] 页面不再出现云歌单编辑、云备份和云分享控件。

### 10.2 视觉和无障碍

- [ ] 开关有清晰的 Semantics label 和当前状态。
- [ ] 同步失败文案显示在状态区域，不只写日志。
- [ ] 375px、768px 宽度下不出现横向溢出。
- [ ] 大字体下按钮、状态和说明可以换行。
- [ ] 所有操作按钮触控区域至少 44×44。
- [ ] 深色主题下文字和状态颜色使用现有 Nora tokens。

## 11. 客户端测试用例

1. 空数据库首次启动：开关为 true，队列数量为 0。
2. 关闭同步后写入收藏：本地状态变化，outbox 数量增加，网络请求数量为 0。
3. 重新开启同步：同一 `operationId` 只提交一次。
4. 同一事件发送两次：服务端只统计一次。
5. 请求超时：事件保持 `uploaded=0`，`attempt_count` 增加。
6. 收到 401：刷新 token 后只重试一次。
7. 收到 `SYNC_CURSOR_EXPIRED`：快照不会覆盖 pending 操作。
8. 两台设备一增一删收藏：最终状态为删除。
9. 播放开始、完成、主动跳过、失败跳过各生成正确事件。
10. 应用重启：outbox、事件和游标均恢复。
11. 清除云端习惯失败：本地未上传事件不删除，页面显示错误。
12. TalkBack/VoiceOver 可以读出同步开关和状态。

## 12. 服务端测试用例

1. 空批次请求成功并返回当前游标。
2. 超过 100 个操作返回 `SYNC_BATCH_TOO_LARGE`。
3. 超过 500 个事件返回 `SYNC_BATCH_TOO_LARGE`。
4. 重复 `operationId` 且 payload 相同：返回原处理结果。
5. 重复 `operationId` 但 payload 不同：返回 `IDEMPOTENCY_KEY_REUSED`。
6. 重复 `eventId`：不重复写入和聚合。
7. 非法字段 `playableUrl`、`token`、`localPath` 被拒绝。
8. 过期游标返回 `SYNC_CURSOR_EXPIRED`。
9. 删除后旧设备更新不能恢复实体。
10. 行为明细超过 180 天后进入聚合并被删除。
11. 清除习惯接口重复调用保持幂等。
12. 服务器重启后事务数据和设备游标一致。

## 13. 开发任务拆分

### 任务 A：本地同步基础设施

修改范围：`cloud_store.dart`、新增同步业务层。

完成标准：同步表创建、schema 迁移、开关读取写入、outbox/事件/游标 CRUD 和重启恢复测试通过。

### 任务 B：v2 服务端协议

修改范围：`server.go`、新增 v2 sync handler、数据库迁移。

完成标准：摘要、批量提交、快照、清除习惯接口可用；鉴权、幂等、大小限制和错误码符合本文。

### 任务 C：播放行为采集

修改范围：`listening_history.dart`、`player_notifier.dart`、同步事件服务。

完成标准：播放生命周期和收藏/歌单操作可生成事件；播放线程不直接发网络请求。

### 任务 D：同步协调器

修改范围：`cloud_repository.dart`、同步业务层。

完成标准：批量发送、确认、游标、冲突、快照恢复、指数退避全部可测试。

### 任务 E：页面重构

修改范围：`cloud_pages.dart`、`app_router.dart`、设置入口和设置搜索。

完成标准：只显示同步管理内容；开关、状态、数量、立即同步和清除习惯可用。

### 任务 F：下线分享和备份

修改范围：路由、云页面、服务端路由、迁移和清理任务。

完成标准：新版本不再产生分享/备份数据；旧接口返回明确下线错误；清理迁移可重复执行。

### 任务 G：发布验证

执行：

```bash
cd mobile
flutter analyze --no-fatal-warnings --no-fatal-infos
```

同时执行 backend 现有 Go 测试、客户端同步测试、服务端接口测试和代表性窗口/大字体验证。

## 14. 完成定义

只有同时满足以下条件才算完成：

1. 同步开关和离线队列可用。
2. 收藏、歌单、用户级设置和听歌行为可以跨设备同步。
3. 断网、服务重启、token 过期和游标失效都有明确恢复路径。
4. 删除优先和墓碑机制经过双设备测试。
5. 页面不再提供云歌单编辑、分享和备份功能。
6. 服务端能够清除行为数据，并执行明细保留策略。
7. 所有本地和服务端测试通过，且完成 UI/无障碍验证。
