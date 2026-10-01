package top.mynora.noramusic.lx

import org.junit.Assert.*
import org.junit.Test

class LxDiagnosticRedactorTest {
  @Test fun removesSecretsBeforeCrossingProcessBoundary() {
    val inputs = listOf(
      "https://example.org/lx?key=secret123",
      "Authorization: Bearer secret123",
      "Cookie: session=secret123",
      """{"key":"secret123","message":"failed"}""",
      "api_key='secret123'",
      "rawScript: secret123",
      "-----BEGIN PRIVATE KEY----- secret123",
      "/data/private/secret123.js",
      "密钥：secret123",
      """https:\/\/example.org\/secret123""",
      """log: {"data":"secret123"}""",
    )
    for (input in inputs) {
      assertFalse(LxDiagnosticRedactor.clean(input).contains("secret123"))
    }
  }

  @Test fun keepsUsefulErrorsAndCapsLongMessages() {
    val text = "SourceTimeout\nHTTP 401\n平台：kw"
    assertEquals(text, LxDiagnosticRedactor.clean(text))
    assertTrue(LxDiagnosticRedactor.clean("测试内容 ".repeat(10000)).length <= 2049)
  }
}
