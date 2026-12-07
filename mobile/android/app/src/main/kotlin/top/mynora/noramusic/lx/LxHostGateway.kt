package top.mynora.noramusic.lx

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryMessenger
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import top.mynora.noramusic.network.BudgetRequest
import top.mynora.noramusic.network.RequestBudgetHost
import top.mynora.noramusic.network.RequestBudgetLedger

/**
 * 主进程侧的 LX 运行时网关：绑定 `:lx_runtime`、下发命令、用单调时钟做每操作
 * watchdog、按代次校验回包、Binder death 时拒绝本代次 pending 并转发 crash。
 *
 * 线程模型：HostApi 方法注册在 Pigeon 后台 TaskQueue 上，可安全阻塞等待回包，
 * 不占用平台线程；Messenger 收发在 "lx-client" 线程；两者都不触碰 JS 线程。
 *
 * 恢复策略分工：本类只负责“检测崩溃 -> 拒绝本代次 -> 转发 crash -> 允许重绑”，
 * “最多一次自动恢复 / 重复崩溃进 failed”的状态机放在 Dart ActiveSourceState，
 * 便于纯 Dart 单测（见交接文档）。
 */
internal class LxHostGateway(
  private val appContext: Context,
  private val eventSink: (LxRuntimeEventDto) -> Unit,
) : LxRuntimeHostApi {

  private val clientThread = HandlerThread("lx-client").also { it.start() }
  private val clientMessenger = Messenger(IncomingHandler())

  @Volatile private var serviceMessenger: Messenger? = null
  @Volatile private var bound = false
  @Volatile private var servicePid = -1
  @Volatile private var bindLatch: CountDownLatch? = null

  @Volatile private var generation = 0L
  @Volatile private var phase = PHASE_IDLE
  @Volatile private var scriptId: String? = null
  @Volatile private var lastLoadRequest: LxLoadRequest? = null

  private val consecutiveCrashes = AtomicInteger(0)

  @Volatile private var pendingLoad: Pending? = null
  private val pendingRequests = ConcurrentHashMap<String, Pending>()
  private val requestPlatforms = ConcurrentHashMap<String, String>()
  private val budgetTickets = ConcurrentHashMap<String, Pair<String, String>>()
  private val budgetOwner = "lx:" + java.util.UUID.randomUUID().toString()
  @Volatile private var pingLatch: CountDownLatch? = null

  private class Pending {
    val latch = CountDownLatch(1)
    @Volatile var kind: String? = null
    @Volatile var payload: String? = null
    @Volatile var errorCode: String? = null
    @Volatile var errorMessage: String? = null
    @Volatile var retryable = false

    fun settleSuccess(kind: String, payload: String?) {
      this.kind = kind
      this.payload = payload
      latch.countDown()
    }

    fun settleError(code: String, message: String, retryable: Boolean) {
      this.kind = KIND_ERROR
      this.errorCode = code
      this.errorMessage = message
      this.retryable = retryable
      latch.countDown()
    }
  }

  private val connection = object : ServiceConnection {
    override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
      if (binder == null) return
      serviceMessenger = Messenger(binder)
      bound = true
      runCatching {
        binder.linkToDeath({ handleBinderDeath() }, 0)
      }
      bindLatch?.countDown()
    }

    override fun onServiceDisconnected(name: ComponentName?) {
      bound = false
      serviceMessenger = null
    }

    override fun onBindingDied(name: ComponentName?) {
      handleBinderDeath()
    }

    override fun onNullBinding(name: ComponentName?) {
      bound = false
      bindLatch?.countDown()
    }
  }

  // ---- HostApi ----

  override fun loadScript(request: LxLoadRequest): LxLoadResult {
    generation = request.runtimeGeneration
    lastLoadRequest = request
    if (consecutiveCrashes.get() >= MAX_CONSECUTIVE_CRASHES) {
      return LxLoadResult(request.runtimeGeneration, null, error("RuntimeFailed", "runtime repeatedly crashed; dispose then retry", false))
    }
    if (!ensureBound()) {
      return LxLoadResult(request.runtimeGeneration, null, error("ServiceUnavailable", "cannot bind :lx_runtime", true))
    }
    val pending = Pending()
    pendingLoad = pending
    phase = PHASE_INITIALIZING
    send(
      LxProtocol.CMD_LOAD,
      LxProtocol.bundleOf(
        LxProtocol.KEY_SCRIPT_ID to request.scriptId,
        LxProtocol.KEY_SCRIPT_SHA256 to request.scriptSha256,
        LxProtocol.KEY_FILE_REF to request.scriptFileReference,
        LxProtocol.KEY_PROTOCOL_VERSION to request.protocolVersion,
        LxProtocol.KEY_GENERATION to request.runtimeGeneration.toInt(),
        LxProtocol.KEY_BUDGET_MS to request.budgetMs,
      ),
    )
    val budget = if (request.budgetMs > 0) request.budgetMs else DEFAULT_HANDSHAKE_MS
    val answered = pending.latch.await(budget, TimeUnit.MILLISECONDS)
    pendingLoad = null
    if (!answered) {
      val timedOut = handleTimeout(request.runtimeGeneration, pendingRequestId = null)
      return LxLoadResult(request.runtimeGeneration, null, timedOut)
    }
    return if (pending.kind == KIND_ERROR) {
      LxLoadResult(request.runtimeGeneration, null, error(pending.errorCode ?: "LoadFailed", pending.errorMessage ?: "load failed", pending.retryable))
    } else {
      consecutiveCrashes.set(0)
      phase = PHASE_READY
      LxLoadResult(request.runtimeGeneration, pending.payload, null)
    }
  }

  override fun requestMusicUrl(request: LxMusicUrlRequest): LxMusicUrlResult {
    if (request.runtimeGeneration != generation || phase != PHASE_READY || serviceMessenger == null) {
      return LxMusicUrlResult(request.requestId, request.runtimeGeneration, null, error("StaleGeneration", "runtime not ready for this generation", false))
    }
    val pending = Pending()
    pendingRequests[request.requestId] = pending
    requestPlatforms[request.requestId] = request.platform
    send(
      LxProtocol.CMD_REQUEST,
      LxProtocol.bundleOf(
        LxProtocol.KEY_REQUEST_ID to request.requestId,
        LxProtocol.KEY_GENERATION to request.runtimeGeneration.toInt(),
        LxProtocol.KEY_PLATFORM to request.platform,
        LxProtocol.KEY_QUALITY to request.quality,
        LxProtocol.KEY_MUSIC_INFO to request.musicInfoJson,
        LxProtocol.KEY_BUDGET_MS to request.remainingBudgetMs,
      ),
    )
    val budget = request.remainingBudgetMs.coerceIn(1, DEFAULT_MUSIC_URL_MS)
    val answered = pending.latch.await(budget, TimeUnit.MILLISECONDS)
    pendingRequests.remove(request.requestId)
    requestPlatforms.remove(request.requestId)
    if (!answered) {
      val timedOut = handleTimeout(request.runtimeGeneration, request.requestId)
      return LxMusicUrlResult(request.requestId, request.runtimeGeneration, null, timedOut)
    }
    return if (pending.kind == KIND_ERROR) {
      LxMusicUrlResult(request.requestId, request.runtimeGeneration, null, error(pending.errorCode ?: "ResolveFailed", pending.errorMessage ?: "resolve failed", pending.retryable))
    } else {
      LxMusicUrlResult(request.requestId, request.runtimeGeneration, pending.payload, null)
    }
  }

  override fun cancelRequest(request: LxCancelRequest): LxAckResult {
    if (request.runtimeGeneration != generation) return LxAckResult(request.runtimeGeneration, null)
    pendingRequests.remove(request.requestId)?.settleError("Cancelled", "cancelled by host", false)
    requestPlatforms.remove(request.requestId)
    send(
      LxProtocol.CMD_CANCEL,
      LxProtocol.bundleOf(
        LxProtocol.KEY_REQUEST_ID to request.requestId,
        LxProtocol.KEY_GENERATION to request.runtimeGeneration.toInt(),
      ),
    )
    return LxAckResult(request.runtimeGeneration, null)
  }

  override fun disposeRuntime(request: LxDisposeRequest): LxAckResult {
    send(
      LxProtocol.CMD_DISPOSE,
      LxProtocol.bundleOf(
        LxProtocol.KEY_GENERATION to request.runtimeGeneration.toInt(),
        LxProtocol.KEY_REASON to request.reason,
      ),
    )
    rejectAllPending("Disposed", "runtime disposed", false)
    unbind()
    phase = PHASE_IDLE
    generation = request.runtimeGeneration
    consecutiveCrashes.set(0)
    return LxAckResult(request.runtimeGeneration, null)
  }

  override fun status(): LxRuntimeStatus =
    LxRuntimeStatus(phase, generation, if (servicePid > 0) servicePid.toLong() else null, scriptId)

  // ---- watchdog ----

  /**
   * 超时后探测 JS 线程是否存活：ping 由服务 js 线程应答，死循环时无回包 ->
   * 校验 PID 身份后 kill 该运行进程；有回包则仅取消本次请求返回可重试超时。
   */
  private fun handleTimeout(gen: Long, pendingRequestId: String?): LxErrorInfo {
    if (jsThreadAlive()) {
      if (pendingRequestId != null) {
        send(LxProtocol.CMD_CANCEL, LxProtocol.bundleOf(LxProtocol.KEY_REQUEST_ID to pendingRequestId, LxProtocol.KEY_GENERATION to gen.toInt()))
      }
      return error("SourceTimeout", "operation exceeded budget", true)
    }
    killRuntimeIfVerified()
    return error("SourceCrashed", "runtime js thread unresponsive", true)
  }

  private fun jsThreadAlive(probeMs: Long = PING_PROBE_MS): Boolean {
    val messenger = serviceMessenger ?: return false
    val latch = CountDownLatch(1)
    pingLatch = latch
    val msg = Message.obtain(null, LxProtocol.CMD_PING).apply { replyTo = clientMessenger }
    val sent = runCatching { messenger.send(msg) }.isSuccess
    if (!sent) return false
    val ok = latch.await(probeMs, TimeUnit.MILLISECONDS)
    pingLatch = null
    return ok
  }

  private fun killRuntimeIfVerified() {
    val pid = servicePid
    if (pid <= 0 || pid == Process.myPid()) {
      Log.w(TAG, "refusing to kill unverified pid")
      return
    }
    Log.w(TAG, "watchdog killing stuck runtime pid=$pid")
    runCatching { Process.killProcess(pid) }
    handleBinderDeath()
  }

  private fun handleBinderDeath() {
    val crashedGen = generation
    val pid = servicePid
    bound = false
    serviceMessenger = null
    servicePid = -1
    phase = PHASE_DEAD
    consecutiveCrashes.incrementAndGet()
    rejectAllPending("SourceCrashed", "runtime process died", true)
    eventSink(
      LxRuntimeEventDto(
        scriptId = scriptId.orEmpty(),
        runtimeGeneration = crashedGen,
        eventType = LxProtocol.EVENT_CRASH,
        requestId = null,
        payloadJson = LxProtocol.errorJson("SourceCrashed", "runtime process died pid=$pid", true, null),
      ),
    )
    runCatching { appContext.unbindService(connection) }
  }

  private fun rejectAllPending(code: String, message: String, retryable: Boolean) {
    RequestBudgetHost.cancelOwner(budgetOwner)
    budgetTickets.clear()
    requestPlatforms.clear()
    pendingLoad?.settleError(code, message, retryable)
    pendingLoad = null
    pendingRequests.values.forEach { it.settleError(code, message, retryable) }
    pendingRequests.clear()
  }

  // ---- binding ----

  private fun ensureBound(timeoutMs: Long = BIND_TIMEOUT_MS): Boolean {
    if (bound && serviceMessenger != null) return true
    val latch = CountDownLatch(1)
    bindLatch = latch
    val intent = Intent(appContext, LxRuntimeService::class.java)
    val requested = runCatching { appContext.bindService(intent, connection, Context.BIND_AUTO_CREATE) }.getOrDefault(false)
    if (!requested) return false
    latch.await(timeoutMs, TimeUnit.MILLISECONDS)
    return bound && serviceMessenger != null
  }

  private fun unbind() {
    bound = false
    serviceMessenger = null
    servicePid = -1
    runCatching { appContext.unbindService(connection) }
  }

  private fun send(what: Int, bundle: Bundle) {
    val messenger = serviceMessenger ?: return
    // Bundle 必须放进 data：obj 不参与跨进程 parcel，命令载荷会整体丢失。
    val msg = Message.obtain(null, what).apply {
      data = bundle
      replyTo = clientMessenger
    }
    runCatching { messenger.send(msg) }.onFailure { Log.w(TAG, "send failed what=$what") }
  }

  private inner class IncomingHandler : Handler(clientThread.looper) {
    override fun handleMessage(msg: Message) {
      val data = msg.data
      data.classLoader = javaClass.classLoader
      when (msg.what) {
        LxProtocol.REPLY -> handleReply(data)
        LxProtocol.EVENT -> handleEvent(data)
        LxProtocol.BUDGET_ACQUIRE -> handleBudget(data)
        LxProtocol.BUDGET_RELEASE -> {
          data.getString("id")?.let { id ->
            if (budgetTickets.remove(id) != null) RequestBudgetHost.release(id)
          }
        }
        LxProtocol.BUDGET_CANCEL -> {
          data.getString("id")?.let { id ->
            if (budgetTickets.remove(id) != null) RequestBudgetHost.cancel(id)
          }
        }
        LxProtocol.BUDGET_COOLDOWN -> {
          budgetTickets[data.getString("id")]?.let { (platform, host) ->
            RequestBudgetHost.coolDown(platform, host, data.getLong("duration"))
          }
        }
        else -> Unit
      }
    }
  }

  private fun handleBudget(data: Bundle) {
    val id = data.getString("id") ?: return
    val host = data.getString("host")?.lowercase() ?: return
    val requestId = data.getString(LxProtocol.KEY_REQUEST_ID)
    val gen = data.getInt(LxProtocol.KEY_GENERATION).toLong()
    val contextPlatform = requestId?.let { requestPlatforms[it] }
    if (gen != generation || (requestId != null && contextPlatform == null)) {
      send(LxProtocol.BUDGET_REPLY, LxProtocol.bundleOf(
        "id" to id, LxProtocol.KEY_ERROR_CODE to "Cancelled",
      ))
      return
    }
    // Attribution comes from the host's RPC context, never script options.
    val knownPlatform = RequestBudgetLedger.knownPlatform(host)
    val platform = contextPlatform ?: knownPlatform ?: "script-init"
    budgetTickets[id] = platform to host
    RequestBudgetHost.acquireFor(budgetOwner, BudgetRequest(
      id, platform, host, if (requestId == null) 1L else 0L, 0L,
      data.getLong(LxProtocol.KEY_BUDGET_MS),
    )) { result ->
      if (result.errorCode != null) budgetTickets.remove(id)
      send(LxProtocol.BUDGET_REPLY, LxProtocol.bundleOf(
        "id" to id, LxProtocol.KEY_ERROR_CODE to result.errorCode,
      ))
    }
  }

  private fun handleReply(data: Bundle) {
    val kind = data.getString(LxProtocol.KEY_WHAT_KIND)
    if (data.containsKey(LxProtocol.KEY_PID)) servicePid = data.getInt(LxProtocol.KEY_PID)
    if (kind == LxProtocol.KIND_STATUS) {
      data.getString(LxProtocol.KEY_PAYLOAD)?.let { phase = it }
      data.getString(LxProtocol.KEY_SCRIPT_ID)?.let { scriptId = it }
      pingLatch?.countDown()
    }
  }

  private fun handleEvent(data: Bundle) {
    val type = data.getString(LxProtocol.KEY_EVENT_TYPE).orEmpty()
    val gen = data.getInt(LxProtocol.KEY_GENERATION).toLong()
    if (data.containsKey(LxProtocol.KEY_PID)) servicePid = data.getInt(LxProtocol.KEY_PID)
    val requestId = data.getString(LxProtocol.KEY_REQUEST_ID)
    val payload = data.getString(LxProtocol.KEY_PAYLOAD)
    when (type) {
      LxProtocol.EVENT_INITED -> {
        scriptId = data.getString(LxProtocol.KEY_SCRIPT_ID) ?: scriptId
        pendingLoad?.settleSuccess(LxProtocol.EVENT_INITED, payload)
      }
      LxProtocol.EVENT_INIT_FAILED -> {
        phase = PHASE_FAILED
        val err = parseError(payload)
        pendingLoad?.settleError(err.first, err.second, err.third)
      }
      LxProtocol.EVENT_RESULT -> {
        if (gen == generation) pendingRequests[requestId]?.settleSuccess(type, payload)
      }
      LxProtocol.EVENT_ERROR -> {
        val err = parseError(payload)
        pendingRequests[requestId]?.settleError(err.first, err.second, err.third)
      }
      LxProtocol.EVENT_CRASH -> handleBinderDeath()
      LxProtocol.EVENT_LOG -> forwardLog(data.getString(LxProtocol.KEY_SCRIPT_ID), gen, requestId, payload)
      LxProtocol.EVENT_UPDATE_ALERT -> forwardUpdateAlert(data.getString(LxProtocol.KEY_SCRIPT_ID), gen, payload)
      else -> Unit
    }
  }

  private fun forwardLog(id: String?, gen: Long, requestId: String?, payload: String?) {
    eventSink(
      LxRuntimeEventDto(
        scriptId = id.orEmpty(),
        runtimeGeneration = gen,
        eventType = LxProtocol.EVENT_LOG,
        requestId = requestId,
        payloadJson = payload,
      ),
    )
  }

  private fun forwardUpdateAlert(id: String?, gen: Long, payload: String?) {
    eventSink(
      LxRuntimeEventDto(
        scriptId = id.orEmpty(),
        runtimeGeneration = gen,
        eventType = LxProtocol.EVENT_UPDATE_ALERT,
        payloadJson = payload,
      ),
    )
  }

  private fun parseError(payload: String?): Triple<String, String, Boolean> {
    if (payload == null) return Triple("RuntimeError", "unknown", false)
    return runCatching {
      val obj = org.json.JSONObject(payload)
      Triple(obj.optString("code", "RuntimeError"), obj.optString("message", ""), obj.optBoolean("retryable", false))
    }.getOrDefault(Triple("RuntimeError", payload, false))
  }

  private fun error(code: String, message: String, retryable: Boolean) = LxErrorInfo(code, message, retryable, null)

  // ---- Pigeon registration on a background task queue ----

  fun register(messenger: BinaryMessenger) {
    val taskQueue = messenger.makeBackgroundTaskQueue()
    registerMethod(messenger, taskQueue, "loadScript") { args -> loadScript(args[0] as LxLoadRequest) }
    registerMethod(messenger, taskQueue, "requestMusicUrl") { args -> requestMusicUrl(args[0] as LxMusicUrlRequest) }
    // Cancellation must not queue behind a blocking musicUrl RPC.
    registerMethod(messenger, messenger.makeBackgroundTaskQueue(), "cancelRequest") { args ->
      cancelRequest(args[0] as LxCancelRequest)
    }
    registerMethod(messenger, taskQueue, "disposeRuntime") { args -> disposeRuntime(args[0] as LxDisposeRequest) }
    registerMethod(messenger, messenger.makeBackgroundTaskQueue(), "status") { status() }
  }

  private fun registerMethod(
    messenger: BinaryMessenger,
    taskQueue: BinaryMessenger.TaskQueue,
    method: String,
    invoke: (List<Any?>) -> Any?,
  ) {
    val channelName = "dev.flutter.pigeon.noramusic.LxRuntimeHostApi.$method"
    val channel = BasicMessageChannel(messenger, channelName, LxRuntimeHostApi.codec, taskQueue)
    channel.setMessageHandler { message, reply ->
      val args = (message as? List<Any?>) ?: emptyList()
      val wrapped: List<Any?> = try {
        listOf(invoke(args))
      } catch (t: Throwable) {
        listOf(t.javaClass.simpleName, t.toString(), "Cause: " + t.cause)
      }
      reply.reply(wrapped)
    }
  }

  fun dispose() {
    RequestBudgetHost.cancelOwner(budgetOwner)
    unbind()
    clientThread.quitSafely()
  }

  companion object {
    private const val TAG = "LxHostGateway"
    private const val KIND_ERROR = "error"
    private const val PHASE_IDLE = "idle"
    private const val PHASE_INITIALIZING = "initializing"
    private const val PHASE_READY = "ready"
    private const val PHASE_FAILED = "failed"
    private const val PHASE_DEAD = "dead"

    private const val DEFAULT_HANDSHAKE_MS = 10_000L
    private const val DEFAULT_MUSIC_URL_MS = 20_000L
    private const val PING_PROBE_MS = 2_000L
    // 冷启动 :lx_runtime 进程在低性能模拟器上可达 5s，3s 会误判为绑定失败；
    // 8s 仍留在 Dart 侧 10s 握手预算之内。
    private const val BIND_TIMEOUT_MS = 8_000L
    private const val MAX_CONSECUTIVE_CRASHES = 2
  }
}
