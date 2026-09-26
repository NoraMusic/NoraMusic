package top.mynora.noramusic.lx

import android.os.Bundle
import org.json.JSONObject

/**
 * 主进程 <-> :lx_runtime 的 Messenger 协议。只传值与受控文件引用，
 * 事件帧上限 256 KiB；脚本内容永不进 Binder 消息。
 */
internal object LxProtocol {
  const val CMD_LOAD = 1
  const val CMD_REQUEST = 2
  const val CMD_CANCEL = 3
  const val CMD_DISPOSE = 4
  const val CMD_PING = 5
  const val BUDGET_ACQUIRE = 20
  const val BUDGET_RELEASE = 21
  const val BUDGET_CANCEL = 22
  const val BUDGET_REPLY = 23
  const val BUDGET_COOLDOWN = 24

  const val REPLY = 10
  const val EVENT = 11

  const val KEY_WHAT_KIND = "kind"
  const val KEY_SCRIPT_ID = "scriptId"
  const val KEY_SCRIPT_SHA256 = "scriptSha256"
  const val KEY_FILE_REF = "fileRef"
  const val KEY_PROTOCOL_VERSION = "protocolVersion"
  const val KEY_GENERATION = "generation"
  const val KEY_BUDGET_MS = "budgetMs"
  const val KEY_REQUEST_ID = "requestId"
  const val KEY_PLATFORM = "platform"
  const val KEY_QUALITY = "quality"
  const val KEY_MUSIC_INFO = "musicInfoJson"
  const val KEY_REASON = "reason"
  const val KEY_PAYLOAD = "payloadJson"
  const val KEY_EVENT_TYPE = "eventType"
  const val KEY_ERROR_CODE = "errorCode"
  const val KEY_ERROR_MESSAGE = "errorMessage"
  const val KEY_RETRYABLE = "retryable"
  const val KEY_CAUSE = "cause"
  const val KEY_PID = "pid"
  const val KEY_TRUNCATED = "truncated"

  const val KIND_LOAD = "load"
  const val KIND_REQUEST = "request"
  const val KIND_ACK = "ack"
  const val KIND_STATUS = "status"

  const val EVENT_INIT = "init"
  const val EVENT_INITED = "inited"
  const val EVENT_INIT_FAILED = "initFailed"
  const val EVENT_RESULT = "result"
  const val EVENT_ERROR = "error"
  const val EVENT_CRASH = "crash"
  const val EVENT_LOG = "log"

  /** 设计文档 13：事件帧上限 256 KiB。 */
  const val MAX_EVENT_FRAME_BYTES = 256 * 1024

  /** 设计文档 13：单响应体 8 MiB。 */
  const val MAX_RESPONSE_BODY_BYTES = 8L * 1024 * 1024

  /** 设计文档 13：在途 HTTP 4。 */
  const val MAX_IN_FLIGHT_HTTP = 4

  /** 设计文档 13：活动 timer 64。 */
  const val MAX_ACTIVE_TIMERS = 64

  /** 设计文档 13：JS heap 64 MiB、栈 1 MiB。 */
  const val JS_HEAP_LIMIT_BYTES = 64 * 1024 * 1024
  const val JS_STACK_LIMIT_BYTES = 1024 * 1024

  /** 设计文档 13：脚本字节上限 9,000,000。 */
  const val MAX_SCRIPT_BYTES = 9_000_000L

  fun bundleOf(vararg pairs: Pair<String, Any?>): Bundle {
    val bundle = Bundle()
    for ((key, value) in pairs) {
      when (value) {
        null -> bundle.putString(key, null)
        is String -> bundle.putString(key, value)
        is Int -> bundle.putInt(key, value)
        is Long -> bundle.putLong(key, value)
        is Boolean -> bundle.putBoolean(key, value)
        else -> throw IllegalArgumentException("unsupported bundle value: $key")
      }
    }
    return bundle
  }

  /** 事件帧超限截断并标记，不静默丢弃整帧。 */
  fun capEventPayload(payload: String?): Pair<String?, Boolean> {
    if (payload == null) return null to false
    val bytes = payload.toByteArray(Charsets.UTF_8)
    if (bytes.size <= MAX_EVENT_FRAME_BYTES) return payload to false
    var cut = payload.length
    while (cut > 0 && payload.substring(0, cut).toByteArray(Charsets.UTF_8).size > MAX_EVENT_FRAME_BYTES) {
      cut -= 1024
    }
    return payload.substring(0, cut.coerceAtLeast(0)) to true
  }

  fun errorJson(code: String, message: String, retryable: Boolean, cause: String?): String =
    JSONObject()
      .put("code", code)
      .put("message", message)
      .put("retryable", retryable)
      .putOpt("cause", cause)
      .toString()
}
