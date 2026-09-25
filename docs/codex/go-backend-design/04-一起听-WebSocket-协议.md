# 04 一起听 WebSocket 协议

## 1. 目标和限制

一起听同步的是房间上下文，不是音频字节：

- 服务端保存房间、成员、队列、控制状态和聊天。
- 房间 `accessCode` 只控制该房间加入，不是注册账号所需的实例邀请码。
- 客户端使用自己的目录、LX 音源、缓存和播放器。
- 服务端禁止传输播放 URL、解析 headers、LX 脚本、脚本状态、文件 URI 和第三方凭据。
- 不承诺不同设备采样级同步，只承诺房间队列和控制指令的版本一致。

WebSocket 地址：

```text
wss://example.invalid/noramusic/api/v1/rooms/{roomId}/ws
```

客户端使用 Authorization 握手 header。禁止把长期 access token 放进 query；如果 Android WebSocket 实现无法设置 header，必须先由认证接口换取短效、单次使用连接票据。

## 2. 房间状态

房间：

```text
Room {
  roomId
  name
  type: duo | multi
  status: active | closed | expired
  version: integer
  ownerId
  joinPolicy: open | code_required
  createdAt
  expiresAt
}
```

成员角色：

```text
owner | admin | member | guest
```

服务端保存的队列项：

```json
{
  "roomItemId": "item_01J...",
  "track": {
    "schemaVersion": 1,
    "key": "kw:100001",
    "title": "受控测试歌曲",
    "artistNames": ["测试作者"],
    "albumTitle": null,
    "durationMs": 180000,
    "coverUrl": null
  },
  "position": 0,
  "requestedBy": "usr_01J..."
}
```

`track` 只能是 `SharedTrackSnapshot` 白名单字段。`sourceCode=local` 首版不能加入跨设备共享队列。

## 3. 消息 envelope

客户端和服务端的每条消息都必须包含：

```json
{
  "type": "room.snapshot",
  "requestId": "req_01J...",
  "operationId": "op_01J...",
  "roomId": "room_01J...",
  "version": 4,
  "payload": {}
}
```

错误：

```json
{
  "type": "room.error",
  "requestId": "req_01J...",
  "operationId": "op_01J...",
  "roomId": "room_01J...",
  "version": 4,
  "error": {
    "code": "VERSION_CONFLICT",
    "message": "房间状态已更新",
    "retryable": true
  }
}
```

服务端广播也必须携带广播发生后的最新 `version`。客户端收到小于本地版本的消息直接丢弃；版本跳跃时请求完整快照。

## 4. 首帧和快照

连接建立后，客户端必须在 deadline 内发送：

```json
{
  "type": "room.join",
  "requestId": "req_join_001",
  "operationId": "op_join_001",
  "roomId": "room_01J...",
  "version": 0,
  "payload": {
    "accessCode": "836254",
    "lastKnownVersion": 0
  }
}
```

服务端校验 Session、房间成员权限和口令后返回 `room.snapshot`：

```json
{
  "type": "room.snapshot",
  "requestId": "req_join_001",
  "operationId": "op_join_001",
  "roomId": "room_01J...",
  "version": 4,
  "payload": {
    "room": {},
    "members": [],
    "queue": [],
    "playback": {
      "currentItemId": "item_01J...",
      "positionMs": 12000,
      "serverTimeMs": 1780000000000,
      "isPlaying": true,
      "mode": "listLoop"
    },
    "messages": []
  }
}
```

服务端可根据 `lastKnownVersion` 返回增量，但首版允许直接返回完整 snapshot，优先保证恢复正确性。

## 5. 消息类型和权限

首版消息类型：

```text
room.join
room.snapshot
room.queue.add
room.queue.remove
room.queue.move
room.play
room.pause
room.seek
room.request-song
room.request-review
room.chat.send
room.leave
room.error
```

权限矩阵：

| 操作 | owner | admin | member | guest |
| --- | --- | --- | --- | --- |
| 修改设置 | 是 | 是 | 否 | 否 |
| 播放控制 | 是 | 是 | 按房间策略 | 否 |
| 加入队列 | 是 | 是 | 是 | 按策略 |
| 删除队列 | 是 | 是 | 自己添加 | 否 |
| 踢出成员 | 是 | 是 | 否 | 否 |
| 发送聊天 | 是 | 是 | 是 | 按策略 |

每次操作都由服务端重新判断权限，不信任客户端角色字段。

## 6. 写操作和版本

写操作的 `operationId` 位于 envelope，`baseVersion` 位于 payload 并须等于 envelope 的 `version`。例如：

```json
{
  "type": "room.queue.add",
  "requestId": "req_02",
  "operationId": "op_queue_add_01",
  "roomId": "room_01J...",
  "version": 4,
  "payload": {
    "baseVersion": 4,
    "track": {
      "schemaVersion": 1,
      "key": "kw:100001",
      "title": "受控测试歌曲",
      "artistNames": ["测试作者"],
      "albumTitle": null,
      "durationMs": 180000,
      "coverUrl": null
    },
    "afterItemId": null
  }
}
```

服务端在一个事务中：

1. 校验消息大小、schema、角色和 operationId。
2. 先查询 `(room_id, operation_id)`，并比较 actor 和请求哈希。
3. 已成功则返回原结果，不重复插入。
4. 新操作的版本不一致则返回 `VERSION_CONFLICT`，不修改队列。
5. 写入队列/播放/聊天数据并递增 `rooms.version`。
6. 提交后向当前成员广播新消息或 snapshot。

客户端重试必须复用同一个 `operationId`。同一 operationId 搭配不同 payload 返回 `IDEMPOTENCY_KEY_REUSED`。

## 7. 重连和连接代次

连接状态：

```text
disconnected -> connecting -> connected
connected -> reconnecting -> connected
reconnecting -> failed
connected -> closed
```

重连退避为 `1/2/4/8/16/30` 秒加抖动并设上限。以下情况停止重连：

- 用户主动离开。
- 房间已关闭或过期。
- 云服务器配置切换或删除。
- Session 刷新失败。
- 服务端返回不可恢复权限错误。

客户端每次连接生成 `connectionGeneration`，回包必须同时匹配 `serverId + roomId + connectionGeneration`；旧连接迟到消息和旧 outbox 不得写入新服务器。

重连 join 携带 `lastKnownVersion` 和最近未确认的 operationId。服务端返回完整 snapshot 和这些 operationId 的已提交结果；客户端只重发仍未确认的操作，按版本更新本地 `room_cache`。

## 8. 心跳和关闭

- 服务端每 20 秒发送 WebSocket ping。
- 10 秒内没有 pong，关闭连接。
- Nginx `proxy_read_timeout` 使用 75 秒，不能依赖无限读超时。
- 客户端必须处理控制帧，不用聊天消息充当心跳。
- 首帧和每次写操作分别设 10 秒 deadline；广播队列必须有长度上限，慢消费者断开后按快照恢复，不能阻塞其它成员或数据库事务。
- 页面销毁只取消页面订阅，不自动发送 leave；用户确认离开后才发送 `room.leave` 并关闭连接。
- 房主解散时广播 `room.snapshot(status=closed)` 或 `room.error(ROOM_CLOSED)`，随后关闭成员连接。

## 9. 播放跟随

`room.play` 和 `room.pause` 至少携带：

```json
{
  "roomItemId": "item_01J...",
  "positionMs": 12000,
  "serverTimeMs": 1780000000000,
  "isPlaying": true
}
```

客户端先校验当前 room item 和 version，再根据本地准备状态跟随：

```text
following
resolving
blockedBySource
offline
```

资源尚未准备完成时显示等待资源，不反复 seek 和重试解析。资源准备完成后再次校验 room item/version；旧歌曲的迟到解析结果直接丢弃。无法解析不改变服务端队列，也不替全房暂停。

## 10. 聊天

- 聊天消息有唯一 `messageId` 和 `operationId`。
- 服务端限制单条长度、每用户发送频率和房间总消息量。
- 消息发送失败返回明确错误，客户端显示发送中/成功/失败并可用同一 operationId 重试。
- 聊天内容不进入播放队列，也不作为用户备份或云歌单内容。
- 日志只记录消息 ID、长度和结果，不记录完整聊天正文。
