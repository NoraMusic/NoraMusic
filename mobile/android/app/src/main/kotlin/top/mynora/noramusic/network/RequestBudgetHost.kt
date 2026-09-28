package top.mynora.noramusic.network

import android.os.SystemClock
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/** Application-scoped owner. No JS runtime or Dart isolate owns counters. */
internal object RequestBudgetHost : RequestBudgetApi {
  private val worker = Executors.newSingleThreadScheduledExecutor { r ->
    Thread(r, "request-budget").apply { isDaemon = true }
  }
  private val ledger = RequestBudgetLedger(SystemClock::elapsedRealtime)
  private val callbacks = mutableMapOf<String, (BudgetReply) -> Unit>()

  init {
    worker.scheduleWithFixedDelay({ drain() }, 0, 20, TimeUnit.MILLISECONDS)
  }

  override suspend fun acquire(request: BudgetRequest): BudgetReply =
    suspendCancellableCoroutine { continuation ->
      acquireFor("dart", request) { result ->
        if (continuation.isActive) continuation.resume(result)
        else cancel(request.id)
      }
      continuation.invokeOnCancellation { cancel(request.id) }
    }

  fun acquireFor(owner: String, request: BudgetRequest, done: (BudgetReply) -> Unit) {
    worker.execute {
      if (request.host.isBlank() || request.platform.isBlank() ||
        request.priority !in 0..3 || request.lane !in 0..2) {
        done(BudgetReply(null, "InvalidBudgetRequest"))
        return@execute
      }
      val r = RequestBudgetLedger.Request(
        request.id, owner, request.platform, request.host.lowercase(),
        request.priority.toInt(), request.lane.toInt(),
        SystemClock.elapsedRealtime() + request.remainingMs.coerceIn(0, 120_000),
      )
      if (!ledger.enqueue(r)) {
        done(BudgetReply(null, "DuplicateRequest"))
      } else {
        callbacks[r.id] = done
        drain()
      }
    }
  }

  private fun drain() {
    for ((r, error) in ledger.drain()) {
      callbacks.remove(r.id)?.invoke(BudgetReply(if (error == null) r.id else null, error))
    }
  }

  override fun cancel(id: String) {
    worker.execute {
      ledger.cancel(id)
      callbacks.remove(id)?.invoke(BudgetReply(null, "Cancelled"))
      drain()
    }
  }

  override fun release(ticket: String) {
    worker.execute { ledger.release(ticket); drain() }
  }

  override fun coolDown(platform: String, host: String, durationMs: Long) {
    worker.execute { ledger.coolDown(platform, host.lowercase(), durationMs); drain() }
  }

  fun cancelOwner(owner: String) {
    worker.execute {
      for (r in ledger.cancelOwner(owner)) {
        callbacks.remove(r.id)?.invoke(BudgetReply(null, "Cancelled"))
      }
      drain()
    }
  }
}
