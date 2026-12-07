package top.mynora.noramusic.lx

import android.app.Service
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.SystemClock
import android.util.Log
import com.whl.quickjs.android.QuickJSLoader
import com.whl.quickjs.wrapper.JSCallFunction
import com.whl.quickjs.wrapper.JSObject
import com.whl.quickjs.wrapper.QuickJSContext
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap

/**
 * 运行在独立进程 `:lx_runtime` 的 QuickJS 宿主。设计文档 13：
 * JS 只在单一 HandlerThread 上创建与调用；HTTP/timer 回到同一线程结算；
 * 死循环无法被中断（wrapper 无 interrupt handler），只能由主进程 watchdog
 * 校验服务身份后 kill 本进程 PID，因此本进程不承载 UI/音频。
 *
 * 主进程通过 Messenger 下发 CMD_*，本服务用 msg.replyTo 回 REPLY/EVENT。
 * 脚本内容永不进 Binder：主进程先把脚本落到 app 私有文件，只传绝对路径，
 * 同 UID 进程可直接读取并在本地重算 sha256。
 */
internal class LxRuntimeService : Service() {
  private lateinit var jsThread: HandlerThread
  private lateinit var jsHandler: Handler
  private val budgetClient = LxBudgetClient { what, data ->
    replyTo?.send(Message.obtain(null, what).apply { this.data = data })
  }
  private val httpBridge = LxHttpBridge(budgetClient)
  private val serverMessenger = Messenger(IncomingHandler())

  @Volatile private var replyTo: Messenger? = null
  @Volatile private var context: QuickJSContext? = null
  @Volatile private var generation = 0
  @Volatile private var scriptId: String? = null
  @Volatile private var phase = PHASE_IDLE

  /** 当前 dispatch 的 requestId 与单调截止点，用于给子 HTTP 计算剩余预算。 */
  @Volatile private var currentRequestId: String? = null
  @Volatile private var currentDeadlineElapsed = 0L

  private val timers = ConcurrentHashMap<String, Runnable>()
  private val requestHttpIds = ConcurrentHashMap<String, MutableSet<String>>()
  private var logWindowStart = 0L
  private var logWindowCount = 0

  override fun onCreate() {
    super.onCreate()
    jsThread = HandlerThread("lx-js").also { it.start() }
    jsHandler = Handler(jsThread.looper)
  }

  override fun onBind(intent: Intent?): IBinder = serverMessenger.binder

  override fun onDestroy() {
    httpBridge.shutdown()
    jsHandler.post { destroyContextLocked() }
    jsThread.quitSafely()
    super.onDestroy()
  }

  private inner class IncomingHandler : Handler() {
    override fun handleMessage(msg: Message) {
      val client = msg.replyTo
      if (client != null) replyTo = client
      val data = msg.data
      when (msg.what) {
        LxProtocol.CMD_LOAD -> handleLoad(data)
        LxProtocol.CMD_REQUEST -> handleRequest(data)
        LxProtocol.CMD_CANCEL -> handleCancel(data)
        LxProtocol.CMD_DISPOSE -> handleDispose(data)
        LxProtocol.CMD_PING -> handlePing()
        LxProtocol.BUDGET_REPLY -> budgetClient.reply(data)
        else -> Unit
      }
    }
  }

  private fun handleLoad(data: Bundle) {
    data.classLoader = javaClass.classLoader
    val id = data.getString(LxProtocol.KEY_SCRIPT_ID).orEmpty()
    val sha = data.getString(LxProtocol.KEY_SCRIPT_SHA256).orEmpty()
    val fileRef = data.getString(LxProtocol.KEY_FILE_REF).orEmpty()
    val gen = data.getInt(LxProtocol.KEY_GENERATION)
    // 握手预算 10 秒，由主进程 watchdog 兜底；这里只用于文件读取阶段。
    jsHandler.post {
      try {
        val source = readAndVerifyScript(fileRef, sha)
        destroyContextLocked()
        generation = gen
        currentDeadlineElapsed = SystemClock.elapsedRealtime() +
          data.getLong(LxProtocol.KEY_BUDGET_MS, 10_000)
        scriptId = id
        phase = PHASE_INITIALIZING
        val ctx = newContext()
        context = ctx
        installScriptInfo(ctx, id, source)
        ctx.evaluate(preload)
        ctx.evaluate(source)
        // inited 由脚本同步或异步触发 __nm_send_inited；缺失由主进程 watchdog 判定失败。
      } catch (t: Throwable) {
        Log.w(TAG, "load failed: ${t.javaClass.simpleName}")
        phase = PHASE_FAILED
        sendEvent(
          LxProtocol.EVENT_INIT_FAILED,
          LxProtocol.bundleOf(
            LxProtocol.KEY_GENERATION to gen,
            LxProtocol.KEY_SCRIPT_ID to id,
            LxProtocol.KEY_PAYLOAD to LxProtocol.errorJson("ScriptLoadFailed", t.message ?: "load failed", false, null),
          ),
        )
      }
    }
  }

  private fun handleRequest(data: Bundle) {
    data.classLoader = javaClass.classLoader
    val requestId = data.getString(LxProtocol.KEY_REQUEST_ID).orEmpty()
    val gen = data.getInt(LxProtocol.KEY_GENERATION)
    val platform = data.getString(LxProtocol.KEY_PLATFORM).orEmpty()
    val quality = data.getString(LxProtocol.KEY_QUALITY).orEmpty()
    val musicInfo = data.getString(LxProtocol.KEY_MUSIC_INFO) ?: "{}"
    val remaining = data.getLong(LxProtocol.KEY_BUDGET_MS)
    if (gen != generation || context == null) {
      sendEvent(
        LxProtocol.EVENT_ERROR,
        LxProtocol.bundleOf(
          LxProtocol.KEY_REQUEST_ID to requestId,
          LxProtocol.KEY_GENERATION to gen,
          LxProtocol.KEY_PAYLOAD to LxProtocol.errorJson("StaleGeneration", "runtime generation mismatch", false, null),
        ),
      )
      return
    }
    jsHandler.post {
      currentRequestId = requestId
      currentDeadlineElapsed = SystemClock.elapsedRealtime() + remaining
      requestHttpIds[requestId] = ConcurrentHashMap.newKeySet()
      val fn = context?.globalObject()?.getJSFunction("__nm_dispatch")
      if (fn == null) {
        dispatchFailed(requestId, "dispatch unavailable")
        return@post
      }
      runCatching { fn.callVoid(requestId, platform, "musicUrl", musicInfo, quality) }
        .onFailure { dispatchFailed(requestId, it.message ?: "dispatch threw") }
    }
  }

  private fun handleCancel(data: Bundle) {
    data.classLoader = javaClass.classLoader
    val requestId = data.getString(LxProtocol.KEY_REQUEST_ID).orEmpty()
    if (data.getInt(LxProtocol.KEY_GENERATION) != generation) return
    requestHttpIds.remove(requestId)?.forEach { httpBridge.cancel(it) }
    replyAck(requestId, data.getInt(LxProtocol.KEY_GENERATION))
  }

  private fun handleDispose(data: Bundle) {
    data.classLoader = javaClass.classLoader
    val reason = data.getString(LxProtocol.KEY_REASON).orEmpty()
    jsHandler.post {
      destroyContextLocked()
      phase = PHASE_IDLE
      replyAck(null, data.getInt(LxProtocol.KEY_GENERATION), reason)
      stopSelf()
    }
  }

  private fun handlePing() {
    // 由 js 线程应答：死循环时该 runnable 永不执行 -> 主进程 watchdog 收不到
    // status 回包，据此判定 JS 卡死并回收本进程 PID（设计文档 13 §9.3）。
    jsHandler.post {
      sendReply(
        LxProtocol.bundleOf(
          LxProtocol.KEY_WHAT_KIND to LxProtocol.KIND_STATUS,
          LxProtocol.KEY_GENERATION to generation,
          LxProtocol.KEY_PID to Process.myPid(),
          LxProtocol.KEY_PAYLOAD to phase,
          LxProtocol.KEY_SCRIPT_ID to scriptId,
        ),
      )
    }
  }

  // ---- QuickJS setup (js thread only) ----

  private fun newContext(): QuickJSContext {
    synchronized(LxRuntimeService::class.java) {
      if (!quickJsReady) {
        QuickJSLoader.init()
        quickJsReady = true
      }
    }
    val ctx = QuickJSContext.create()
    ctx.setMemoryLimit(LxProtocol.JS_HEAP_LIMIT_BYTES)
    ctx.setMaxStackSize(LxProtocol.JS_STACK_LIMIT_BYTES)
    ctx.setGCThreshold(LxProtocol.JS_HEAP_LIMIT_BYTES / 2)
    val global = ctx.globalObject()
    global.setProperty("__nm_http_request", hostHttp())
    global.setProperty("__nm_http_cancel", hostHttpCancel())
    global.setProperty("__nm_timer_schedule", hostTimerSchedule())
    global.setProperty("__nm_timer_cancel", hostTimerCancel())
    global.setProperty("__nm_console", hostConsole())
    global.setProperty("__nm_crypto", hostCrypto())
    global.setProperty("__nm_base64_encode", hostBase64Encode())
    global.setProperty("__nm_base64_decode", hostBase64Decode())
    global.setProperty("__nm_base64_encode_bytes", hostBase64EncodeBytes())
    global.setProperty("__nm_base64_decode_bytes", hostBase64DecodeBytes())
    global.setProperty("__nm_aes_encrypt", hostAesEncrypt())
    global.setProperty("__nm_rsa_encrypt", hostRsaEncrypt())
    global.setProperty("__nm_random_bytes", hostRandomBytes())
    global.setProperty("__nm_send_inited", hostSendInited())
    global.setProperty("__nm_update_alert", hostUpdateAlert())
    global.setProperty("__nm_dispatch_done", hostDispatchDone())
    global.setProperty("__nm_dispatch_failed", hostDispatchFailed())
    return ctx
  }

  private fun installScriptInfo(ctx: QuickJSContext, id: String, source: String) {
    val header = LxScriptHeader.parse(source)
    val info = JSONObject()
      .put("scriptId", id)
      .put("env", "mobile")
      .put("name", header.name)
      .put("description", header.description)
      .toString()
    val obj = ctx.parseJSON(info)
    ctx.globalObject().setProperty("__nm_script_info", obj)
  }

  private val preload by lazy {
    assets.open("flutter_assets/assets/lx/runtime.js").bufferedReader().use { it.readText() }
  }

  private fun destroyContextLocked() {
    httpBridge.cancelAll()
    timers.values.forEach { jsHandler.removeCallbacks(it) }
    timers.clear()
    requestHttpIds.clear()
    currentRequestId = null
    runCatching { context?.destroy() }
    context = null
  }

  // ---- host bridge functions ----

  private fun hostHttp() = JSCallFunction { args ->
    val id = str(args, 0)
    val url = str(args, 1)
    val options = str(args, 2)
    val reqId = currentRequestId
    if (reqId != null) requestHttpIds[reqId]?.add(id)
    val remaining = (currentDeadlineElapsed - SystemClock.elapsedRealtime()).coerceAtLeast(0)
    val deadline = currentDeadlineElapsed
    val gen = generation
    httpBridge.submit(id, url, options, remaining, reqId, gen) { result ->
      jsHandler.post {
        if (generation != gen) return@post
        if (reqId != null && !requestHttpIds.containsKey(reqId)) return@post
        currentRequestId = reqId
        currentDeadlineElapsed = deadline
        val fn = context?.globalObject()?.getJSFunction("__nm_http_done") ?: return@post
        runCatching { fn.callVoid(id, result.errorJson, result.responseJson, result.body, result.bodyIsBase64) }
      }
    }
    null
  }

  private fun hostHttpCancel() = JSCallFunction { args ->
    httpBridge.cancel(str(args, 0))
    null
  }

  private fun hostTimerSchedule() = JSCallFunction { args ->
    val id = str(args, 0)
    val ms = num(args, 1).toLong()
    val requestId = currentRequestId
    val deadline = currentDeadlineElapsed
    val gen = generation
    if (timers.size >= LxProtocol.MAX_ACTIVE_TIMERS && !timers.containsKey(id)) {
      Log.w(TAG, "timer cap reached")
    } else {
      val runnable = Runnable {
        timers.remove(id)
        if (gen != generation) return@Runnable
        if (requestId != null && !requestHttpIds.containsKey(requestId)) return@Runnable
        currentRequestId = requestId
        currentDeadlineElapsed = deadline
        val fn = context?.globalObject()?.getJSFunction("__nm_timer_fire")
        runCatching { fn?.callVoid(id) }
      }
      timers[id] = runnable
      jsHandler.postDelayed(runnable, ms.coerceAtLeast(0))
    }
    null
  }

  private fun hostTimerCancel() = JSCallFunction { args ->
    val id = str(args, 0)
    timers.remove(id)?.let { jsHandler.removeCallbacks(it) }
    null
  }

  private fun hostConsole() = JSCallFunction { args ->
    val level = str(args, 0).takeIf { it in setOf("log", "debug", "info", "warn", "error") } ?: "info"
    sendLog(level, str(args, 1))
    null
  }

  private fun sendLog(level: String, message: String) {
    val now = SystemClock.elapsedRealtime()
    if (now - logWindowStart >= 1000) {
      logWindowStart = now
      logWindowCount = 0
    }
    // Bound Binder/UI traffic even when a script logs in a tight loop.
    if (++logWindowCount > 31) return
    val payload = if (logWindowCount == 31) {
      "warn: 日志过于频繁，已省略本秒后续记录"
    } else {
      "$level: ${LxDiagnosticRedactor.clean(message)}"
    }
    sendEvent(
      LxProtocol.EVENT_LOG,
      LxProtocol.bundleOf(
        LxProtocol.KEY_SCRIPT_ID to scriptId,
        LxProtocol.KEY_GENERATION to generation,
        LxProtocol.KEY_PAYLOAD to payload,
      ),
    )
  }

  private fun hostCrypto() = JSCallFunction { args ->
    try {
      LxCrypto.crypto(str(args, 0), if (args.size > 1) args[1] as? String else null)
    } catch (t: Throwable) {
      Log.w(TAG, "crypto failed: ${t.javaClass.simpleName}")
      throw IllegalArgumentException(t.message ?: "crypto failed")
    }
  }

  private fun hostBase64Encode() = JSCallFunction { args -> LxCrypto.base64Encode(str(args, 0)) }
  private fun hostBase64Decode() = JSCallFunction { args -> LxCrypto.base64Decode(str(args, 0)) }
  private fun hostBase64EncodeBytes() = JSCallFunction { args ->
    LxCrypto.base64EncodeBytes(str(args, 0))
  }
  private fun hostBase64DecodeBytes() = JSCallFunction { args ->
    LxCrypto.base64DecodeBytes(str(args, 0))
  }
  private fun hostAesEncrypt() = JSCallFunction { args ->
    LxCrypto.aesEncryptBytes(
      dataBase64 = str(args, 0),
      mode = str(args, 1),
      keyBase64 = str(args, 2),
      ivBase64 = str(args, 3),
    )
  }
  private fun hostRsaEncrypt() = JSCallFunction { args ->
    LxCrypto.rsaEncryptBytes(str(args, 0), str(args, 1))
  }
  private fun hostRandomBytes() = JSCallFunction { args ->
    LxCrypto.randomBytes(num(args, 0).toInt())
  }

  private fun hostSendInited() = JSCallFunction { args ->
    val payload = str(args, 0)
    phase = PHASE_READY
    sendEvent(
      LxProtocol.EVENT_INITED,
      LxProtocol.bundleOf(
        LxProtocol.KEY_GENERATION to generation,
        LxProtocol.KEY_SCRIPT_ID to scriptId,
        LxProtocol.KEY_PID to Process.myPid(),
        LxProtocol.KEY_PAYLOAD to payload,
      ),
    )
    null
  }

  private fun hostUpdateAlert() = JSCallFunction { args ->
    val (payload, truncated) = LxProtocol.capEventPayload(str(args, 0))
    sendEvent(
      LxProtocol.EVENT_UPDATE_ALERT,
      LxProtocol.bundleOf(
        LxProtocol.KEY_SCRIPT_ID to scriptId,
        LxProtocol.KEY_GENERATION to generation,
        LxProtocol.KEY_PAYLOAD to payload,
        LxProtocol.KEY_TRUNCATED to truncated,
      ),
    )
    null
  }

  private fun hostDispatchDone() = JSCallFunction { args ->
    val requestId = str(args, 0)
    val envelope = str(args, 1)
    requestHttpIds.remove(requestId)?.forEach { httpBridge.cancel(it) }
    val (payload, truncated) = LxProtocol.capEventPayload(envelope)
    sendEvent(
      LxProtocol.EVENT_RESULT,
      LxProtocol.bundleOf(
        LxProtocol.KEY_REQUEST_ID to requestId,
        LxProtocol.KEY_GENERATION to generation,
        LxProtocol.KEY_SCRIPT_ID to scriptId,
        LxProtocol.KEY_PAYLOAD to payload,
        LxProtocol.KEY_TRUNCATED to truncated,
      ),
    )
    null
  }

  private fun hostDispatchFailed() = JSCallFunction { args ->
    val requestId = str(args, 0)
    dispatchFailed(requestId, str(args, 1))
    null
  }

  private fun dispatchFailed(requestId: String, message: String) {
    requestHttpIds.remove(requestId)?.forEach { httpBridge.cancel(it) }
    sendEvent(
      LxProtocol.EVENT_ERROR,
      LxProtocol.bundleOf(
        LxProtocol.KEY_REQUEST_ID to requestId,
        LxProtocol.KEY_GENERATION to generation,
        LxProtocol.KEY_SCRIPT_ID to scriptId,
        LxProtocol.KEY_PAYLOAD to LxProtocol.errorJson("ResolveFailed", message, false, null),
      ),
    )
  }

  // ---- script file ----

  private fun readAndVerifyScript(fileRef: String, expectedSha256: String): String {
    val file = File(fileRef)
    if (!file.exists() || !file.isFile) throw IllegalArgumentException("script file missing")
    if (file.length() > LxProtocol.MAX_SCRIPT_BYTES) throw IllegalArgumentException("script exceeds 9,000,000 bytes")
    val bytes = file.readBytes()
    val actual = sha256Hex(bytes)
    if (!actual.equals(expectedSha256, ignoreCase = true)) {
      throw SecurityException("script sha256 mismatch")
    }
    return String(bytes, Charsets.UTF_8)
  }

  private fun sha256Hex(bytes: ByteArray): String {
    val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
    val sb = StringBuilder(digest.size * 2)
    for (b in digest) sb.append(String.format("%02x", b))
    return sb.toString()
  }

  // ---- messaging ----

  private fun sendEvent(eventType: String, extra: Bundle) {
    val bundle = Bundle(extra).apply {
      putString(LxProtocol.KEY_EVENT_TYPE, eventType)
      putInt(LxProtocol.KEY_PID, Process.myPid())
    }
    // Bundle 必须放进 data：obj 不参与跨进程 parcel。
    val message = Message.obtain(null, LxProtocol.EVENT).apply { data = bundle }
    runCatching { replyTo?.send(message) }.onFailure { Log.w(TAG, "event send failed: $eventType") }
  }

  private fun sendReply(bundle: Bundle) {
    val message = Message.obtain(null, LxProtocol.REPLY).apply { data = bundle }
    runCatching { replyTo?.send(message) }.onFailure { Log.w(TAG, "reply send failed") }
  }

  private fun replyAck(requestId: String?, gen: Int, reason: String? = null) {
    sendReply(
      LxProtocol.bundleOf(
        LxProtocol.KEY_WHAT_KIND to LxProtocol.KIND_ACK,
        LxProtocol.KEY_REQUEST_ID to requestId,
        LxProtocol.KEY_GENERATION to gen,
        LxProtocol.KEY_PID to Process.myPid(),
        LxProtocol.KEY_REASON to reason,
      ),
    )
  }

  private fun str(args: Array<out Any?>, i: Int): String =
    if (args.size > i) args[i]?.toString().orEmpty() else ""

  private fun num(args: Array<out Any?>, i: Int): Double = when {
    args.size <= i -> 0.0
    args[i] is Number -> (args[i] as Number).toDouble()
    else -> args[i]?.toString()?.toDoubleOrNull() ?: 0.0
  }

  private fun QuickJSContext.globalObject(): JSObject = getGlobalObject()

  companion object {
    private const val TAG = "LxRuntimeService"
    const val PHASE_IDLE = "idle"
    const val PHASE_INITIALIZING = "initializing"
    const val PHASE_READY = "ready"
    const val PHASE_FAILED = "failed"

    @Volatile private var quickJsReady = false
  }
}
