package top.mynora.noramusic.lx

import java.net.ConnectException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import javax.net.ssl.SSLHandshakeException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LxHttpFailureTest {
  @Test fun distinguishesNetworkFailuresWithoutLeakingExceptionDetails() {
    val secret = "https://host.example/music?token=secret"
    val cases = listOf(
      UnknownHostException(secret) to "script host DNS lookup failed",
      ConnectException(secret) to "script host connection failed",
      SSLHandshakeException(secret) to "script TLS handshake failed",
      SocketTimeoutException(secret) to "script HTTP request timed out",
    )
    for ((error, expected) in cases) {
      val failure = LxHttpFailures.classify(error, false)
      assertEquals(expected, failure.message)
      assertFalse(failure.message.contains(secret))
    }
    assertEquals("SourceTimeout", LxHttpFailures.classify(cases.last().first, false).code)
    assertEquals("AccessRestricted", LxHttpFailures.classify(cases[2].first, false).code)
  }

  @Test fun preservesBudgetAndCancellationSignals() {
    assertEquals("RateLimited", LxHttpFailures.classify(IllegalStateException("RateLimited"), false).code)
    assertEquals("SourceTimeout", LxHttpFailures.classify(IllegalStateException("SourceTimeout"), false).code)
    val cancelled = LxHttpFailures.classify(ConnectException("refused"), true)
    assertEquals("Cancelled", cancelled.code)
    assertFalse(cancelled.retryable)
    assertTrue(LxHttpFailures.classify(ConnectException("refused"), false).retryable)
  }
}
