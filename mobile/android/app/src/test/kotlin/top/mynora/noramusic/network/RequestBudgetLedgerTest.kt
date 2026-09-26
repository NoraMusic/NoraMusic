package top.mynora.noramusic.network

import org.junit.Assert.*
import org.junit.Test

class RequestBudgetLedgerTest {
  private var now = 0L
  private val ledger = RequestBudgetLedger { now }
  private fun request(
    id: String, platform: String = "kw", host: String = "catalog.example",
    priority: Int = 1, lane: Int = 0, owner: String = "dart", deadline: Long = 120_000,
  ) = RequestBudgetLedger.Request(id, owner, platform, host, priority, lane, deadline)

  @Test fun mixedScriptAndDartShareHostSpacingAndConcurrency() {
    ledger.enqueue(request("dart"))
    ledger.enqueue(request("script", platform = "other", owner = "script"))
    assertEquals(listOf("dart"), ledger.drain().map { it.first.id })
    now = 999
    assertTrue(ledger.drain().isEmpty())
    now = 1000
    assertEquals(listOf("script"), ledger.drain().map { it.first.id })
    ledger.enqueue(request("third", platform = "third"))
    now = 2000
    assertTrue(ledger.drain().isEmpty())
    ledger.release("dart")
    assertEquals("third", ledger.drain().single().first.id)
    ledger.release("dart")
    assertEquals(2, ledger.inFlight)
  }

  @Test fun globalAndMediaLimitsReserveCapacity() {
    repeat(4) { ledger.enqueue(request("$it", "p$it", "h$it", lane = if (it < 3) 1 else 0)) }
    assertEquals(listOf("0", "1", "3"), ledger.drain().map { it.first.id })
    ledger.enqueue(request("4", "p4", "h4"))
    assertEquals("4", ledger.drain().single().first.id)
    ledger.enqueue(request("5", "p5", "h5"))
    assertTrue(ledger.drain().isEmpty())
    assertEquals(4, ledger.inFlight)
  }

  @Test fun priorityIsStableAndCancelledQueuedRequestNeverStarts() {
    ledger.enqueue(request("preload", priority = 3))
    ledger.enqueue(request("play", priority = 0))
    assertEquals("play", ledger.drain().single().first.id)
    ledger.cancel("preload")
    ledger.release("play")
    now = 1000
    assertTrue(ledger.drain().isEmpty())
  }

  @Test fun rollingWindowDoesNotResetOnRelease() {
    repeat(30) {
      now = it * 1000L
      ledger.enqueue(request("$it"))
      assertNull(ledger.drain().single().second)
      ledger.release("$it")
    }
    now = 30_000
    ledger.enqueue(request("blocked"))
    assertTrue(ledger.drain().isEmpty())
    now = 60_000
    assertEquals("blocked", ledger.drain().single().first.id)
  }

  @Test fun cooldownCoversBothHostAndPlatformAndFailsShortDeadlines() {
    ledger.coolDown("kw", "catalog.example", 60_000)
    ledger.enqueue(request("same-platform", host = "other", deadline = 30_000))
    ledger.enqueue(request("same-host", platform = "other", deadline = 30_000))
    assertEquals(listOf("RateLimited", "RateLimited"), ledger.drain().map { it.second })
    ledger.enqueue(request("long"))
    assertTrue(ledger.drain().isEmpty())
    now = 60_000
    assertNull(ledger.drain().single().second)
  }

  @Test fun ownerDeathReleasesActiveAndQueuedOnlyForThatOwner() {
    ledger.enqueue(request("active", owner = "script"))
    ledger.drain()
    ledger.enqueue(request("queued", owner = "script"))
    ledger.enqueue(request("dart"))
    assertEquals("queued", ledger.cancelOwner("script").single().id)
    assertEquals(0, ledger.inFlight)
    now = 1000
    assertEquals("dart", ledger.drain().single().first.id)
  }

  @Test fun timeoutAndDuplicateAreTerminal() {
    ledger.enqueue(request("expired", deadline = 1))
    assertFalse(ledger.enqueue(request("expired")))
    now = 1
    assertEquals("SourceTimeout", ledger.drain().single().second)
    assertEquals(0, ledger.inFlight)
  }

  @Test fun knownHostAndContextAreBothChargedAcrossDifferentHosts() {
    ledger.enqueue(request("mixed", platform = "mg", host = "search.kuwo.cn"))
    assertNull(ledger.drain().single().second)
    ledger.release("mixed")
    ledger.enqueue(request("kw", platform = "kw", host = "another.kuwo.cn"))
    ledger.enqueue(request("mg", platform = "mg", host = "unknown.example"))
    assertTrue(ledger.drain().isEmpty())
    now = 1000
    assertEquals(listOf("kw", "mg"), ledger.drain().map { it.first.id })
    ledger.coolDown("mg", "search.kuwo.cn", 60_000)
    ledger.enqueue(request("frozen-kw", platform = "kw", host = "third.example", deadline = 20_000))
    assertEquals("RateLimited", ledger.drain().single().second)
  }
}
