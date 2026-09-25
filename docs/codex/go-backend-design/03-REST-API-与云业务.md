# 03 REST API 与云业务

## 1. 路由总表

所有路径为 Go 内部路径，外部部署前缀由 Nginx 去除。客户端必须通过已校验的 base URI 和 `api/v1/...` 路径段构建绝对地址，不能用字符串拼接或把 `/api/v1` 解析到域名根。

| 方法 | 路径 | 鉴权 | 说明 |
| --- | --- | --- | --- |
| `POST` | `/api/v1/auth/register` | 否 | 带实例邀请码注册 |
| `POST` | `/api/v1/auth/login` | 否 | 创建用户 Session |
| `POST` | `/api/v1/auth/logout` | 用户 | 撤销当前 Session |
| `POST` | `/api/v1/auth/refresh` | refresh | 刷新并轮转 Session |
| `GET` | `/api/v1/account` | 用户 | 当前账户 |
| `GET` | `/api/v1/playlists` | 用户 | 歌单摘要 |
| `POST` | `/api/v1/playlists` | 用户 | 创建歌单 |
| `PUT` | `/api/v1/playlists/{id}` | 用户 | 版本更新 |
| `DELETE` | `/api/v1/playlists/{id}` | 用户 | 删除歌单 |
| `POST` | `/api/v1/sync` | 用户 | 增量同步 |
| `POST` | `/api/v1/share` | 用户 | 创建分享 |
| `GET` | `/api/v1/share/{id}` | 视策略 | 读取分享 |
| `DELETE` | `/api/v1/share/{id}` | 创建者 | 撤销分享 |
| `POST` | `/api/v1/backup` | 用户 | 上传云备份 |
| `GET` | `/api/v1/backup` | 用户 | 备份列表 |
| `GET` | `/api/v1/backup/{id}` | 用户 | 下载备份 |
| `DELETE` | `/api/v1/backup/{id}` | 用户 | 删除备份 |
| `POST` | `/api/v1/rooms` | 用户 | 创建房间 |
| `POST` | `/api/v1/rooms/join` | 用户 | 加入房间 |
| `GET` | `/api/v1/rooms/{id}` | 成员 | 读取快照 |
| `GET` | `/api/v1/updates` | 否 | 检查更新 |
| `GET` | `/api/v1/updates/assets/{id}` | 否 | 下载更新资产 |
| `GET` | `/api/v1/health` | 否 | 最小服务健康信息 |
| `GET` | `/api/v1/diagnostics` | 管理员 | 服务端诊断摘要 |

WebSocket `/api/v1/rooms/{id}/ws` 见第 4 章。

## 2. 认证中间件

用户请求使用：

```http
Authorization: Bearer <access-token>
X-Request-Id: req-client-generated
```

服务端生成或校验 `requestId`，所有响应的 `X-Request-Id` 头都携带它，JSON envelope 内也包含它。跨服务器切换时，客户端不能复用旧服务器的 Session；每个 `serverId + accountId` 独立保存 outbox、cursor、room cache 和 token。

401 只表示当前 NoraMusic 云 Session 无效；平台请求 401、脚本请求 401、AI 请求 401 不能触发 NoraMusic 登出。

## 3. 云歌单

### 3.1 创建和读取

创建请求：

```json
{
  "operationId": "op_pl_create_001",
  "title": "我的歌单",
  "description": "云端同步",
  "entries": [
    {
      "trackKey": "kw:100001",
      "snapshot": {
        "schemaVersion": 1,
        "key": "kw:100001",
        "title": "受控测试歌曲",
        "artistNames": ["测试作者"],
        "albumTitle": null,
        "durationMs": 180000,
        "coverUrl": null
      }
    }
  ]
}
```

服务端响应包含 `id`、`version`、`ownerId`、完整安全 entries、创建/更新时间。服务端不检查平台歌曲是否存在，不把歌名搜索结果替换成新的 SongKey。

### 3.2 版本更新

更新请求使用 `If-Match` 或 body `baseVersion`，首版统一使用 body：

```json
{
  "operationId": "op_pl_update_001",
  "baseVersion": 12,
  "title": "新名称",
  "entries": []
}
```

成功时单事务完成：

1. 校验 owner 和字段白名单。
2. 检查 `baseVersion` 等于当前版本。
3. 写入歌单和条目。
4. `version + 1`。
5. 写入 `sync_changes`。
6. 记录幂等结果。

版本不一致返回 `409 VERSION_CONFLICT`；仍使用统一错误 envelope，冲突详情放在 `error.details`：

```json
{
  "error": {
    "code": "VERSION_CONFLICT",
    "message": "云端数据已经更新",
    "retryable": false,
    "fieldErrors": {},
    "details": {
      "serverVersion": 13,
      "serverEntity": {}
    },
    "requestId": "req_..."
  }
}
```

客户端保留本地和云端版本，交给用户选择合并；服务端不替客户端静默覆盖本地未同步操作。

删除歌单同样要求 `operationId` 和 `baseVersion`；首次删除写入同步删除标记，重复请求返回原结果。旧版本返回冲突，不能删除他人歌单或在重试时把新建的同 ID 资源误删。

## 4. 增量同步

`POST /api/v1/sync`

请求：

```json
{
  "deviceId": "device_01J...",
  "cursor": 12,
  "operations": [
    {
      "operationId": "op_13",
      "type": "playlist.rename",
      "entityId": "pl_001",
      "baseVersion": 12,
      "payload": {
        "title": "新名称"
      }
    }
  ]
}
```

响应：

```json
{
  "data": {
    "ackedOperationIds": ["op_13"],
    "changes": [],
    "conflicts": [],
    "nextCursor": 13
  },
  "requestId": "req_..."
}
```

规则：

- `deviceId` 由客户端生成并持久化，不作为账号密码或安全凭据。
- 同一 `operationId` 重试必须返回同一业务结果；请求 hash 不一致返回 `IDEMPOTENCY_KEY_REUSED`。
- 服务端先应用当前请求中的可执行操作，再按提交序列返回该用户从 `cursor` 之后有界分页的变化；`nextCursor` 只指向本页最后一项，不能越过未返回的变化。
- 版本冲突进入 `conflicts`，不推进该操作的确认状态。
- 用户解决冲突后提交新 `operationId` 和新的 `baseVersion`；不能用原 operationId 改写 payload。
- cursor 小于当前账户 `min_supported_cursor` 时返回 `SYNC_CURSOR_EXPIRED` 并要求客户端重新拉取完整云状态、合并本地 outbox；不能把全局序号空档误判为过期，也不能返回假空列表。
- 客户端只有在收到 ack 后清理 outbox；取消、超时和 5xx 都保留 outbox。
- 未登录本地修改不自动归属未来账户；首次绑定账号时需要客户端明确确认上传。

## 5. 分享

创建：

```json
{
  "operationId": "op_share_001",
  "type": "track",
  "targetId": "kw:100001",
  "title": "受控测试歌曲",
  "snapshot": {
    "schemaVersion": 1,
    "key": "kw:100001",
    "title": "受控测试歌曲",
    "artistNames": ["测试作者"],
    "albumTitle": null,
    "durationMs": 180000,
    "coverUrl": null
  },
  "accessPolicy": "public",
  "expiresAt": null
}
```

`type=track` 时 `snapshot` 是一条 `SharedTrackSnapshot`；`type=album|playlist` 时 `snapshot` 是展示名称、可选封面和有序 `tracks` 数组（每项为 SongKey 与 `SharedTrackSnapshot`，最多 500 条）。服务端分别限制总字节和深度，只保存创建时快照，不代查第三方目录。`targetId` 是原始目标稳定 ID；`sourceCode=local` 的在线曲目分享一律拒绝。

响应包含：

```json
{
  "data": {
    "shareId": "shr_01J...",
    "publicUrl": "https://example.invalid/noramusic/share/shr_01J...",
    "status": "active",
    "expiresAt": null
  },
  "requestId": "req_..."
}
```

规则：

- 创建分享需要用户 Session；公开读取可以匿名。撤销只能由创建者执行，重复撤销返回同一最终状态。
- `publicUrl` 只由可信 `PUBLIC_BASE_URL` 生成，不能读取任意 Host。
- 公开读取不需要登录；过期或撤销返回 `410`，不是空内容成功。
- `GET /share/{id}` 是对外规范链接；其页面/重定向实现必须保留部署前缀。应用拿到 `shareId` 后通过 `/api/v1/share/{id}` 取得 JSON。
- 分享内容只能是安全快照和歌曲身份，不承诺其它设备一定有可播放资源；在线歌曲分享拒绝 `sourceCode=local`。公开 HTML 页面只展示转义后的文本，不直接信任快照标题或封面。

## 6. 云备份

### 6.1 上传

`POST /api/v1/backup` 使用 `multipart/form-data`：

```text
operationId=op_backup_001
schemaVersion=1
checksum=sha256:<hex>
encrypted=false
file=<nova-backup.json>
```

服务端流程：

1. 认证用户并检查 `Content-Length` 与配置上限（缺少此 header 时仍需流式限制）。
2. 写入随机 staging 文件，流式限制最大字节数。
3. 校验 multipart 元数据与文件外层 manifest 的 schemaVersion、加密标识、文件完整写入及原始字节 SHA-256；未加密备份再校验明文 JSON 白名单，已加密备份内容由客户端在恢复前校验，服务端不持有解密密钥。
4. 原子移动到同一文件系统的用户隔离目录。
5. 在事务中登记 `backups`；若崩溃留下无登记文件，启动清理任务回收。
6. 返回 `backupId`、大小、checksum 和创建时间。

取消、超时、checksum 错误、JSON 非法或数据库失败都删除 staging 和未登记的最终文件，不能留下可见备份记录。相同 `operationId` 重试先查既有成功记录，返回同一 `backupId`，不重复占用配额。

### 6.2 列表、下载和删除

- 列表只返回当前用户的元数据，不返回文件内容。
- 下载前检查 owner、状态和 range 规则；服务端不解密或修改备份内容。
- 删除采用软删除登记加文件清理；文件清理失败保留 `deleting`，由后台清理任务重试。
- 首版备份限制为 16 MiB；Nginx `client_max_body_size` 可配置更大但不能突破应用限制。
- 客户端导出时排除 access/refresh token、音频、本地路径、LX 脚本、播放 URL、第三方密钥和完整 providerPayload。对于加密备份，服务端无法检查明文；不能宣称已验证这些字段不存在。

## 7. 房间 REST

创建：

```json
{
  "operationId": "op_room_create_001",
  "name": "深夜华语金曲房",
  "type": "multi",
  "accessCode": "836254",
  "joinPolicy": "code_required"
}
```

响应必须返回 `roomId`、名称、类型、版本和相对于服务器 base 的 `websocketPath`。房间口令只用于加入校验，不在普通详情快照中返回；数据库保存哈希，不保存明文。

加入请求携带 `operationId`、`roomId`、`accessCode`，服务端校验房间口令与成员资格；注册邀请码不参与房间加入。同一用户重复加入不会产生第二个成员。加入响应只返回成员可见的快照和 WebSocket 路径。创建、加入、详情和 WebSocket 鉴权最终都由服务端执行，客户端隐藏按钮不能作为安全边界。

## 8. 更新和诊断

更新检查：

```http
GET /api/v1/updates?platform=android&currentVersion=1.0.0
```

返回版本、变更说明、assetId、大小、SHA-256、签名元数据和兼容范围。没有新版本时返回明确的 `upToDate`；云不可用时客户端显示不可用，不能伪装为最新。

health 只返回：

```json
{
  "data": {
    "service": "noramusic",
    "apiVersion": "v1",
    "serverInstanceId": "instance_...",
    "publicCapabilities": ["share", "updates", "rooms"]
  }
}
```

不返回环境变量、文件路径、SQLite 错误、用户数量、管理员信息或配置密钥。`diagnostics` 需管理员授权，只返回服务版本、迁移版本、SQLite/WAL 健康、磁盘摘要和依赖状态。
