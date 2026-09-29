package top.mynora.noramusic.lx

import org.junit.Assert.assertEquals
import org.junit.Test

class LxScriptHeaderTest {
  @Test fun readsOriginalHeaderValuesWithoutDisplayTruncation() {
    val source = "\uFEFF \r\n/*!\r\n * @name Source Name\r\n * @description A description kept exactly as declared\r\n * @version 3\r\n */\n"
    assertEquals(
      LxScriptHeader("Source Name", "A description kept exactly as declared"),
      LxScriptHeader.parse(source),
    )
  }

  @Test fun usesFirstNonEmptyValuesAndIgnoresScriptBody() {
    val source = """
      /*
       * @name
       * @name First
       * @name Second
       * @description Details
       */
      // @name From body
    """.trimIndent()
    assertEquals(LxScriptHeader("First", "Details"), LxScriptHeader.parse(source))
  }

  @Test fun missingOrUnterminatedHeaderReturnsEmptyStrings() {
    assertEquals(LxScriptHeader(), LxScriptHeader.parse("lx.send('inited', {})"))
    assertEquals(LxScriptHeader(), LxScriptHeader.parse("/* @name incomplete"))
  }
}
