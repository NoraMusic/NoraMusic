# LX 运行时与 HTTP 桥

## 1. Android 进程边界

建议结构：

```text
Flutter/Dart
  -> Pigeon typed API
  -> Android 主进程 LX Gateway
  -> Binder/Messenger
  -> :lx_runtime 服务进程
  -> QuickJS worker thread
```

页面不能直接启动脚本进程或调用 JS。播放器、页面和下载任务只依赖 `LxRuntimeGateway`。

## 2. 运行时生命周期

```text
idle
  -> importing
  -> validating
  -> imported
  -> initializing
  -> ready
  -> failed
```

激活、停用、进程死亡和重启都会递增 `runtimeGeneration`。任何回包必须同时检查：

```text
scriptId
scriptSha256
runtimeGeneration
requestId
```

进程重启后必须重新握手，不能使用数据库中的旧 `ready` 状态。

## 3. HTTP 请求 envelope

脚本 HTTP 只能通过宿主提供的受限工具：

```json
{
  "url": "https://example.invalid/api",
  "options": {
    "method": "GET",
    "headers": {},
    "timeout": 13000,
    "binary": false
  }
}
```

宿主负责：

- URL scheme 校验。
- method、headers、form、formData 和 body 构造。
- timeout 和 cancellation。
- response body 大小限制。
- JSON、text、base64 三种响应类型。
- 结构化状态码和响应头。
- 脱敏日志。

脚本不能直接使用任意 socket、文件系统、Java 反射或未受控原生网络 API。

## 4. 取消和 deadline

取消链路：

```text
页面/播放器取消
  -> RequestScope cancellation
  -> Pigeon cancel(requestId)
  -> 主进程取消 ticket
  -> Binder 转发
  -> OkHttp Call.cancel
  -> QuickJS 请求返回取消错误
```

Future timeout 只能结束等待，不能替代真正停止脚本死循环。死循环由独立 watchdog 终止运行时服务进程，再以新 generation 启动并重新握手。

## 5. 响应限制

- 目录/详情类响应限制最大 body 大小。
- 二进制响应使用 base64 只适合受控小响应。
- 音频大文件不能通过 LX HTTP bridge 读入内存，必须走媒体传输。
- 超限、HTML 错误页和 malformed JSON 都必须进入结构化错误。
