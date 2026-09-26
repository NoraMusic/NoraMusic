package top.mynora.noramusic.network

import java.util.ArrayDeque

/** Deterministic accounting core. All callers use one main-process instance. */
internal class RequestBudgetLedger(private val now: () -> Long) {
  data class Request(
    val id: String,
    val owner: String,
    val platform: String,
    val host: String,
    val priority: Int,
    val lane: Int,
    val deadline: Long,
  )
  private class Bucket {
    val starts = ArrayDeque<Long>()
    var active = 0
    var cooldown = 0L
  }
  private val platforms = mutableMapOf<String, Bucket>()
  private val hosts = mutableMapOf<String, Bucket>()
  private val active = mutableMapOf<String, Request>()
  private val waiting = linkedMapOf<String, Request>()
  val inFlight: Int get() = active.size

  fun enqueue(request: Request): Boolean {
    if (request.id in waiting || request.id in active || waiting.size >= 256) return false
    waiting[request.id] = request
    return true
  }

  /** Returns terminal errors and admissions, in stable priority/FIFO order. */
  fun drain(): List<Pair<Request, String?>> {
    val time = now()
    val results = mutableListOf<Pair<Request, String?>>()
    for (r in waiting.values.sortedBy { it.priority }) {
      val ps = platformNames(r.platform, r.host).map {
        platforms.getOrPut(it) { Bucket() }
      }
      val h = hosts.getOrPut(r.host) { Bucket() }
      val buckets = ps + h
      val error = when {
        time >= r.deadline -> "SourceTimeout"
        buckets.any { it.cooldown >= r.deadline } -> "RateLimited"
        else -> null
      }
      if (error != null) {
        waiting.remove(r.id)
        results.add(r to error)
        continue
      }
      if (active.size >= 4 || buckets.any { !available(it, time) }) continue
      if (r.lane != 0 && active.values.count { it.lane == r.lane } >= 2) continue
      waiting.remove(r.id)
      active[r.id] = r
      for (b in buckets) {
        b.starts.addLast(time)
        b.active++
      }
      results.add(r to null)
    }
    return results
  }

  private fun available(b: Bucket, time: Long): Boolean {
    while (b.starts.isNotEmpty() && b.starts.first <= time - 60_000) b.starts.removeFirst()
    return b.active < 2 && b.cooldown <= time && b.starts.size < 30 &&
      (b.starts.isEmpty() || time - b.starts.last >= 1_000)
  }

  fun cancel(id: String): Request? {
    val pending = waiting.remove(id)
    release(id)
    return pending
  }

  fun release(id: String) {
    val r = active.remove(id) ?: return
    for (platform in platformNames(r.platform, r.host)) {
      platforms[platform]?.let { it.active-- }
    }
    hosts[r.host]?.let { it.active-- }
  }

  fun cancelOwner(owner: String): List<Request> {
    val pending = waiting.values.filter { it.owner == owner }
    for (r in pending) waiting.remove(r.id)
    for (r in active.values.filter { it.owner == owner }) release(r.id)
    return pending
  }

  fun coolDown(platform: String, host: String, durationMs: Long) {
    val until = now() + durationMs.coerceIn(0, 86_400_000)
    for (name in platformNames(platform, host)) {
      val bucket = platforms.getOrPut(name) { Bucket() }
      bucket.cooldown = maxOf(bucket.cooldown, until)
    }
    val h = hosts.getOrPut(host) { Bucket() }
    h.cooldown = maxOf(h.cooldown, until)
  }

  private fun platformNames(context: String, host: String): Set<String> =
    setOfNotNull(context, knownPlatform(host))

  companion object {
    fun knownPlatform(host: String): String? = when {
      host == "kuwo.cn" || host.endsWith(".kuwo.cn") -> "kw"
      host == "kugou.com" || host.endsWith(".kugou.com") -> "kg"
      host == "music.163.com" || host.endsWith(".music.163.com") -> "wy"
      host == "y.qq.com" || host.endsWith(".y.qq.com") -> "tx"
      host == "music.migu.cn" || host.endsWith(".music.migu.cn") -> "mg"
      else -> null
    }
  }
}
