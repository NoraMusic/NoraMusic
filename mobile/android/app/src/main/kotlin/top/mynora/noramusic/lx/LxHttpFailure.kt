package top.mynora.noramusic.lx

import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import javax.net.ssl.SSLException

internal data class LxHttpFailure(
  val code: String,
  val message: String,
  val retryable: Boolean,
)

internal object LxHttpFailures {
  fun classify(error: Throwable, cancelled: Boolean): LxHttpFailure {
    if (cancelled || error.message == "Cancelled" || error is InterruptedException) {
      return LxHttpFailure("Cancelled", "script HTTP request cancelled", false)
    }
    if (error.message == "RateLimited") {
      return LxHttpFailure("RateLimited", "script host rate limited", true)
    }
    if (error.message == "SourceTimeout" || error is SocketTimeoutException) {
      return LxHttpFailure("SourceTimeout", "script HTTP request timed out", true)
    }
    return when (error) {
      is UnknownHostException ->
        LxHttpFailure("ResourceUnavailable", "script host DNS lookup failed", true)
      is ConnectException, is NoRouteToHostException ->
        LxHttpFailure("ResourceUnavailable", "script host connection failed", true)
      is SSLException ->
        LxHttpFailure("AccessRestricted", "script TLS handshake failed", false)
      is SecurityException ->
        LxHttpFailure("AccessRestricted", "script HTTP request blocked", false)
      else ->
        LxHttpFailure("ResourceUnavailable", "script HTTP request failed", true)
    }
  }
}
