package top.mynora.noramusic.lx

import android.net.Uri
import android.os.SystemClock
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import org.json.JSONObject

/**
 * 受限 HTTP bridge。默认拒绝 loopback/私网/link-local/凭据嵌入/非 HTTP(S)，
 * 逐次重定向与 DNS 解析结果重新校验。明文 HTTP 仅在 debug 显式白名单主机放开。
 */
internal class LxHttpBridge(private val budget: LxBudgetClient) {
  data class Result(
    val errorJson: String?,
    val responseJson: String?,
    val body: String?,
    val bodyIsBase64: Boolean,
  )

  private val executor: ExecutorService =
    Executors.newCachedThreadPool { runnable ->
      Thread(runnable, "lx-http").apply { isDaemon = true }
    }
  private val cancelled = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()
  private val connections = java.util.concurrent.ConcurrentHashMap<String, HttpURLConnection>()
  private val tasks = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()

  fun submit(
    id: String,
    url: String,
    optionsJson: String,
    remainingBudgetMs: Long,
    requestId: String?,
    generation: Int,
    onDone: (Result) -> Unit,
  ) {
    val submittedAt = SystemClock.elapsedRealtime()
    tasks.add(id)
    executor.execute {
      try {
        val remaining = remainingBudgetMs - (SystemClock.elapsedRealtime() - submittedAt)
        onDone(execute(id, url, optionsJson, remaining, requestId, generation))
      } catch (t: Throwable) {
        val code = if (cancelled.contains(id)) "Cancelled"
        else if (t is java.net.SocketTimeoutException) "SourceTimeout"
        else t.message?.takeIf {
          it in setOf("Cancelled", "SourceTimeout", "RateLimited")
        } ?: "ResourceUnavailable"
        onDone(
          Result(
            errorJson = LxProtocol.errorJson(code, "script HTTP request failed", code != "Cancelled", null),
            responseJson = null,
            body = null,
            bodyIsBase64 = false,
          ),
        )
      } finally {
        connections.remove(id)?.disconnect()
        cancelled.remove(id)
        tasks.remove(id)
      }
    }
  }

  fun cancel(id: String) {
    if (!tasks.contains(id)) return
    cancelled.add(id)
    budget.cancel(id)
    connections.remove(id)?.disconnect()
  }

  fun cancelAll() {
    budget.cancelAll()
    tasks.toList().forEach(::cancel)
  }

  fun shutdown() {
    cancelAll()
    executor.shutdownNow()
  }

  private fun execute(
    id: String,
    url: String,
    optionsJson: String,
    remainingBudgetMs: Long,
    requestId: String?,
    generation: Int,
  ): Result {
    val options = runCatching { JSONObject(optionsJson) }.getOrDefault(JSONObject())
    val startedAt = SystemClock.elapsedRealtime()
    var current = url
    var hops = 0
    var retries = 0
    val retryableRead = resolveMethod(options) in setOf("GET", "HEAD")
    while (true) {
      if (cancelled.contains(id)) {
        return Result(LxProtocol.errorJson("Cancelled", "request cancelled", false, null), null, null, false)
      }
      val uri = validate(current) ?: return Result(
        LxProtocol.errorJson("AccessRestricted", "url failed host policy", false, current),
        null,
        null,
        false,
      )
      val elapsed = SystemClock.elapsedRealtime() - startedAt
      val budgetLeft = remainingBudgetMs - elapsed
      if (budgetLeft <= 0) {
        return Result(LxProtocol.errorJson("SourceTimeout", "script http budget exhausted", false, null), null, null, false)
      }
      val ticket = budget.acquire(id, uri.host!!, requestId, generation, budgetLeft)
      try {
      if (cancelled.contains(id)) {
        return Result(LxProtocol.errorJson("Cancelled", "request cancelled", false, null), null, null, false)
      }
      val leftAfterQueue = remainingBudgetMs - (SystemClock.elapsedRealtime() - startedAt)
      if (leftAfterQueue <= 0) throw IllegalStateException("SourceTimeout")
      val timeout = leftAfterQueue.coerceAtMost(DEFAULT_SUB_HTTP_MS).toInt()
      val connection = (URL(uri.toString()).openConnection() as HttpURLConnection).apply {
        instanceFollowRedirects = false
        connectTimeout = timeout
        readTimeout = timeout
        requestMethod = resolveMethod(options)
        for (name in headerNames(options)) {
          if (isForbiddenHeader(name)) continue
          setRequestProperty(name, options.getJSONObject("headers").optString(name))
        }
      }
      connections[id] = connection
      val body = options.optString("body", "")
      if (body.isNotEmpty() && connection.requestMethod != "GET") {
        connection.doOutput = true
        connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
      }
      val status = connection.responseCode
      if (status == 429) {
        val raw = connection.getHeaderField("Retry-After")
        val seconds = raw?.toLongOrNull()
        val date = raw?.let {
          runCatching { java.time.ZonedDateTime.parse(it, java.time.format.DateTimeFormatter.RFC_1123_DATE_TIME).toInstant().toEpochMilli() }.getOrNull()
        }
        val duration = seconds?.coerceIn(0, 86400)?.times(1000)
          ?: date?.minus(System.currentTimeMillis())?.coerceAtLeast(0) ?: 60_000
        budget.coolDown(ticket, duration)
      }
      if (retryableRead && status in setOf(500, 502, 503, 504) && retries < 2) {
        connections.remove(id)?.disconnect()
        retryPause(id, ++retries, startedAt + remainingBudgetMs)
        continue
      }
      if (isRedirect(status)) {
        val location = connection.getHeaderField("Location") ?: break
        connection.disconnect()
        hops += 1
        if (hops > MAX_REDIRECTS) {
          return Result(LxProtocol.errorJson("AccessRestricted", "too many redirects", false, null), null, null, false)
        }
        current = runCatching { URL(URL(current), location).toString() }.getOrNull()
          ?: return Result(LxProtocol.errorJson("AccessRestricted", "bad redirect location", false, location), null, null, false)
        continue
      }
      val bytes = readCapped(connection, id, startedAt + remainingBudgetMs)
      val headers = JSONObject()
      connection.headerFields.forEach { (key, values) ->
        if (key != null) headers.put(key, values.joinToString(", "))
      }
      val responseJson = JSONObject()
        .put("status", status)
        .put("headers", headers)
        .put("finalUrl", current)
        .toString()
      val isText = isTextual(connection.contentType)
      return Result(
        errorJson = null,
        responseJson = responseJson,
        body = if (bytes == null) null else if (isText) String(bytes, Charsets.UTF_8) else android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP),
        bodyIsBase64 = bytes != null && !isText,
      )
      } catch (error: IOException) {
        if (!retryableRead || retries >= 2) throw error
        connections.remove(id)?.disconnect()
        retryPause(id, ++retries, startedAt + remainingBudgetMs)
      } finally {
        connections.remove(id)?.disconnect()
        budget.release(ticket)
      }
    }
    return Result(LxProtocol.errorJson("ResourceUnavailable", "redirect loop", false, null), null, null, false)
  }

  private fun retryPause(id: String, attempt: Int, deadline: Long) {
    val until = SystemClock.elapsedRealtime() + attempt * 200L
    while (SystemClock.elapsedRealtime() < until) {
      if (cancelled.contains(id)) throw IllegalStateException("Cancelled")
      if (SystemClock.elapsedRealtime() >= deadline) throw IllegalStateException("SourceTimeout")
      Thread.sleep(25)
    }
  }

  private fun readCapped(connection: HttpURLConnection, id: String, deadline: Long): ByteArray? {
    val stream: InputStream = runCatching { connection.inputStream }.getOrNull()
      ?: connection.errorStream ?: return null
    val out = ByteArrayOutputStream()
    val buffer = ByteArray(16 * 1024)
    stream.use { input ->
      while (true) {
        if (cancelled.contains(id)) throw IllegalStateException("Cancelled")
        val remaining = deadline - SystemClock.elapsedRealtime()
        if (remaining <= 0) throw IllegalStateException("SourceTimeout")
        connection.readTimeout = remaining.coerceAtMost(DEFAULT_SUB_HTTP_MS).toInt()
        val read = input.read(buffer)
        if (read < 0) break
        out.write(buffer, 0, read)
        if (out.size() > LxProtocol.MAX_RESPONSE_BODY_BYTES) {
          throw IllegalStateException("response body exceeds 8 MiB")
        }
      }
    }
    return out.toByteArray()
  }

  private fun resolveMethod(options: JSONObject): String =
    when (options.optString("method", "GET").uppercase()) {
      "GET", "POST", "HEAD", "PUT", "DELETE", "PATCH" -> options.optString("method", "GET").uppercase()
      else -> "GET"
    }

  private fun headerNames(options: JSONObject): List<String> {
    val headers = options.optJSONObject("headers") ?: return emptyList()
    return headers.keys().asSequence().toList()
  }

  private fun isForbiddenHeader(name: String): Boolean =
    name.equals("Host", true) ||
      name.equals("Connection", true) ||
      name.equals("Content-Length", true)

  private fun isRedirect(status: Int) = status == 301 || status == 302 || status == 303 || status == 307 || status == 308

  private fun isTextual(contentType: String?): Boolean {
    if (contentType == null) return true
    val lower = contentType.lowercase()
    return lower.contains("json") || lower.contains("text") || lower.contains("xml") || lower.contains("javascript")
  }

  /** 校验 scheme/凭据/主机策略/DNS 解析结果。返回 null 表示拒绝。 */
  private fun validate(raw: String): Uri? {
    val uri = runCatching { Uri.parse(raw) }.getOrNull() ?: return null
    val scheme = uri.scheme?.lowercase()
    if (scheme != "http" && scheme != "https") return null
    if (uri.userInfo != null) return null
    val host = uri.host ?: return null
    if (DEBUG_ONLY_HOSTS.contains(host.lowercase())) {
      if (!top.mynora.noramusic.BuildConfig.DEBUG) return null
      return uri
    }
    if (scheme == "http" && !PLAIN_HTTP_ALLOWED) return null
    val addresses = runCatching { InetAddress.getAllByName(host) }.getOrNull() ?: return null
    if (addresses.any { it.isLoopbackAddress || it.isLinkLocalAddress || it.isSiteLocalAddress || it.isAnyLocalAddress }) {
      return null
    }
    return uri
  }

  companion object {
    /** 设计文档 13：子 HTTP 默认 13 秒。 */
    const val DEFAULT_SUB_HTTP_MS = 13_000L
    const val MAX_REDIRECTS = 5

    /** Release 不对所有主机开放明文 HTTP；首版整体关闭。 */
    const val PLAIN_HTTP_ALLOWED = false

    /** debug-only 主机例外，须显式配置（设计文档 13）。 */
    val DEBUG_ONLY_HOSTS = setOf("127.0.0.1", "localhost", "10.0.2.2")
  }
}
