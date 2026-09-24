# 16 一起听房间与 WebSocket 协议

## 1. 房间目标

一起听是共享播放上下文。房间状态由服务端 snapshot 和 version 驱动，客户端不能只依赖本地按钮结果。

这是 P2 可选云功能。云未配置时仅房间入口显示 CloudNotConfigured，不影响发现和本地播放器。服务端同步歌曲标识、必要快照和控制指令，**不转发音频、播放 URL、脚本或凭据**；每台设备用自己的客户端目录/音源解析。

支持：

- 创建房间。
- 双人/多人房。
- 房间名称和类型。
- 口令。
- 成员和角色。
- 共享队列。
- 点歌请求和审批。
- 播放控制。
- 聊天。
- 断线重连。
- 房间过期和解散。

## 2. 创建和加入

创建请求：

```json
{
  "name": "深夜华语金曲房",
  "type": "multi",
  "accessCode": "836254",
  "joinPolicy": "code_required"
}
```

响应必须返回：

```json
{
  "room": {
    "roomId": "room-001",
    "name": "深夜华语金曲房",
    "type": "multi",
    "version": 1
  },
  "connection": {
    "websocketPath": "api/v1/rooms/room-001/ws"
  }
}
```

房间详情页只读取响应或 snapshot，不能写固定房间名和口令。

`websocketPath` 是相对于服务器挂载 base 的路径，不是域名根路径。首版优先根据 roomId 使用 `15` 的 endpoint builder 构建；若使用服务端字段，校验其与预期房间 endpoint 一致，不能盲目接受跨域 URL。

## 3. 角色和权限

角色：

- `owner`
- `admin`
- `member`
- `guest`

权限示例：

| 操作 | owner | admin | member | guest |
| --- | --- | --- | --- | --- |
| 修改房间设置 | 是 | 是 | 否 | 否 |
| 播放控制 | 是 | 是 | 按策略 | 否 |
| 加入队列 | 是 | 是 | 是 | 按策略 |
| 删除队列 | 是 | 是 | 自己添加 | 否 |
| 踢出成员 | 是 | 是 | 否 | 否 |
| 聊天 | 是 | 是 | 是 | 按策略 |

服务端最终校验权限，客户端隐藏按钮不能作为安全措施。

## 4. WebSocket 连接

连接：

```text
base=https://xx.zha.top/noramusic/
-> wss://xx.zha.top/noramusic/api/v1/rooms/{roomId}/ws
```

首帧发送 join：

房间鉴权使用该服务器会话的握手 Authorization（Android 原生 WS 可设置 header）；如需临时票据则短效单次消费，禁止长效 Token 放 URL。连接只在创建/加入房间后建立，无活动房间不保活空连接。

```json
{
  "type": "room.join",
  "requestId": "req-1",
  "operationId": "op-1",
  "roomId": "room-001",
  "version": 0,
  "payload": {
    "accessCode": "836254",
    "lastKnownVersion": 0
  }
}
```

## 5. 通用消息 envelope

所有消息必须包含：

```json
{
  "type": "room.snapshot",
  "requestId": "req-1",
  "operationId": "op-1",
  "roomId": "room-001",
  "version": 4,
  "payload": {}
}
```

错误：

```json
{
  "type": "room.error",
  "requestId": "req-1",
  "operationId": "op-1",
  "roomId": "room-001",
  "version": 4,
  "error": {
    "code": "VERSION_CONFLICT",
    "message": "房间状态已更新",
    "retryable": true
  }
}
```

## 6. 消息类型

```text
room.join
room.snapshot
room.queue.add
room.queue.remove
room.queue.move
room.play
room.pause
room.request-song
room.request-review
room.chat.send
room.leave
room.error
```

服务端广播的消息也必须带最新 version。客户端按 version 丢弃旧消息。

## 7. 快照

`room.snapshot` 至少包含：

```json
{
  "room": {
    "roomId": "room-001",
    "name": "深夜华语金曲房",
    "version": 4
  },
  "members": [],
  "queue": [],
  "playback": {
    "currentIndex": 0,
    "positionMs": 12000,
    "isPlaying": true,
    "mode": "listLoop"
  }
}
```

客户端收到 snapshot：

1. 校验 roomId。
2. 如果 version 小于本地，丢弃。
3. 如果存在待确认 operation，匹配并确认。
4. 更新 `room_cache` 和页面状态。
5. 根据房间播放策略决定本地播放器是否跟随。

## 8. 操作和冲突

每个写操作有 `operationId`，客户端重试必须复用。服务端幂等返回同一结果。

如果 version 冲突：

1. 暂停发送后续依赖操作。
2. 请求最新 snapshot。
3. 合并可重放操作，或提示用户重新提交。
4. 不直接覆盖服务端队列。

## 9. 重连

连接状态：

```text
disconnected
connecting
connected
reconnecting
failed
closed
```

重连使用指数退避并设置上限。重连时带 `lastKnownVersion` 和最近 operationId，服务端返回增量或完整 snapshot。

房间页面销毁时只退出当前页面订阅；用户确认离开后才发送 `room.leave` 并关闭连接。

## 10. 聊天

- 消息有唯一 messageId。
- 客户端展示发送中、成功、失败。
- 重试复用 operationId。
- 服务端限制长度和频率。
- 页面只显示当前房间消息，不把聊天写入播放队列。

## 11. 房间过期和同账号多设备

- 过期房间进入 `expired`，不能继续写操作。
- 房主解散后服务端广播 `room.error` 或 `room.snapshot(status=closed)`。
- 同账号多设备需要记录 deviceId。
- 播放控制冲突按服务端 version 和房间策略处理。

## 12. WebSocket 测试

- join 成功得到 snapshot。
- 错误口令返回结构化错误。
- 重复 operationId 不重复插入队列。
- 旧 version 消息被丢弃。
- 断线后能恢复 snapshot。
- 房间解散后页面进入不可用状态。
- 无权限操作不依赖客户端隐藏按钮。

## 13. 共享元数据与设备独立播放

`room.queue.add` payload：

```json
{
  "itemId": "room-entry-1",
  "track": {
    "schemaVersion": 1,
    "key": {"sourceCode": "kw", "remoteSongId": "100001"},
    "title": "受控测试歌曲",
    "artistNames": ["测试作者"],
    "durationMs": 180000
  },
  "afterItemId": null
}
```

服务端只校验 schema/长度/权限/operationId，不通过平台验证或补全歌曲。客户端 snapshot 中每项包含独立 roomItemId、SongKey、SharedTrackSnapshot、position、requestedBy。禁止嵌入 PlayableResource、providerPayload、文件 URI、脚本 ID/内容及 headers。

`sourceCode=local` 不具备跨设备可解析身份，首版不允许加入共享队列或创建在线歌曲分享；可在本机生成无在线播放承诺的海报。不能上传本地路径让其它设备尝试打开。

接收队列后，客户端以 SongKey 查本地资产和目录元数据，必要时按 ID 补查，使用自己的激活音源。加入者无音源也能加入、看队列和聊天；本机播放显示 NoActiveSource，不改变服务端播放指令、不替全房暂停。源不支持/地区不可用同理。

如果当前平台明确没有资源，且用户开启了 `autoSourceSwitchEnabled`，本机可以按 `13` 的固定顺序为当前设备寻找候选平台；这是本地播放/下载解析动作，不修改房间的原始 `SongKey`、共享队列或服务端播放状态。切源请求不通过房间 WebSocket 发送，也不把实际 URL、脚本、匹配尝试或本地文件路径上传给房间。

房间同步的是原始歌曲身份和安全快照；不同设备可能通过不同平台或音源得到不同录音版本，因此只承诺队列和控制指令一致，不承诺音频字节、音质或采样级同步一致。每台设备都应在本地显示 `originalTrackKey` 和 `resolvedTrackKey/actualSourceCode` 的差异。

`room.play` 带 roomItemId、positionMs、serverTimeMs、isPlaying、版本；本地以估算时差和已准备资源计算目标位置。尚在解析时记录“等待资源”，不反复 seek/重新解析。资源准备后先校验当前房间 item/version 再跟随；旧项解析晚到丢弃。网络延迟/音频版本差异不承诺采样级同步。

每设备维护 `LocalRoomPlaybackStatus=following/resolving/blockedBySource/offline`，与服务端 RoomSession 分离；可广播无敏感信息的准备状态，不上传失败 URL。离开房间后解除远程控制，是否保留当前本地队列由确认选项决定。

## 14. 心跳、隔离及断线策略

- 心跳与 Nginx 采用 `15` 的 20 秒 ping、10 秒 pong deadline、75 秒代理读超时。移动系统挂起导致断线是正常情况，恢复后重连取 snapshot，不伪装永久在线。
- 重连退避 1/2/4/8/16/30 秒加抖动，用户主动退出、配置清除、鉴权失败或房间解散时停止。鉴权过期先刷新云会话，失败仅房间 NeedsLogin。
- `serverId + roomId + connectionGeneration` 校验每次回包；配置变化关闭旧连接、丢弃旧操作，不把旧云 outbox 发新服务器。
- 云断线不销毁播放器；首版暂停跟随指令，允许当前已准备音频继续。不得本地擅自切队列后伪称全房同步；用户离开后恢复普通本地模式。
- 测试两台设备使用不同音源或一台无源；双方歌曲身份一致、各自 URL 不上传；根域/子路径 WS 均可握手和空闲保活。
- 自动切源开关关闭时不发候选平台请求；开启后只在明确无资源时执行一次，超时/限流/认证失败不触发请求风暴。
