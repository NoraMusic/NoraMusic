package top.mynora.noramusic.lx

import android.os.Bundle
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** IPC admission only. The isolated runtime never owns a budget counter. */
internal class LxBudgetClient(private val send: (Int, Bundle) -> Unit) {
  private class Pending(val httpId: String) {
    val latch = CountDownLatch(1)
    @Volatile var error: String? = "SourceTimeout"
  }
  private val pending = ConcurrentHashMap<String, Pending>()

  fun acquire(httpId: String, host: String, requestId: String?, generation: Int, remainingMs: Long): String {
    val id = UUID.randomUUID().toString()
    val waiter = Pending(httpId)
    pending[id] = waiter
    try {
      send(LxProtocol.BUDGET_ACQUIRE, LxProtocol.bundleOf(
        "id" to id, "host" to host, LxProtocol.KEY_REQUEST_ID to requestId,
        LxProtocol.KEY_GENERATION to generation, LxProtocol.KEY_BUDGET_MS to remainingMs,
      ))
      waiter.latch.await(remainingMs.coerceAtLeast(1), TimeUnit.MILLISECONDS)
      waiter.error?.let { throw IllegalStateException(it) }
      return id
    } catch (t: Throwable) {
      send(LxProtocol.BUDGET_CANCEL, LxProtocol.bundleOf("id" to id))
      throw t
    } finally {
      pending.remove(id)
    }
  }

  fun reply(data: Bundle) {
    val id = data.getString("id") ?: return
    val waiter = pending[id]
    if (waiter == null) {
      if (data.getString(LxProtocol.KEY_ERROR_CODE) == null) release(id)
      return
    }
    waiter.let {
      it.error = data.getString(LxProtocol.KEY_ERROR_CODE)
      it.latch.countDown()
    }
  }

  fun release(id: String) = send(LxProtocol.BUDGET_RELEASE, LxProtocol.bundleOf("id" to id))

  fun coolDown(id: String, millis: Long) =
    send(LxProtocol.BUDGET_COOLDOWN, LxProtocol.bundleOf("id" to id, "duration" to millis))

  fun cancelAll() {
    for ((id, waiter) in pending) {
      send(LxProtocol.BUDGET_CANCEL, LxProtocol.bundleOf("id" to id))
      waiter.error = "Cancelled"
      waiter.latch.countDown()
    }
  }

  fun cancel(httpId: String) {
    for ((id, waiter) in pending) {
      if (waiter.httpId != httpId) continue
      send(LxProtocol.BUDGET_CANCEL, LxProtocol.bundleOf("id" to id))
      waiter.error = "Cancelled"
      waiter.latch.countDown()
    }
  }
}
