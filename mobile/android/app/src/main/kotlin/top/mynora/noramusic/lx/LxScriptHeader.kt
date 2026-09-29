package top.mynora.noramusic.lx

internal data class LxScriptHeader(val name: String = "", val description: String = "") {
  companion object {
    private val tag = Regex("^@([A-Za-z][A-Za-z0-9_-]*)\\s*(.*)$")

    fun parse(source: String): LxScriptHeader {
      val body = source.removePrefix("\uFEFF").trimStart()
      if (!body.startsWith("/*")) return LxScriptHeader()
      val end = body.indexOf("*/", 2)
      if (end < 0) return LxScriptHeader()

      var name: String? = null
      var description: String? = null
      for (line in body.substring(2, end).lineSequence()) {
        val match = tag.matchEntire(line.trim().trimStart('*').trimStart()) ?: continue
        val value = match.groupValues[2].trim()
        if (value.isEmpty()) continue
        when (match.groupValues[1].lowercase()) {
          "name" -> name = name ?: value
          "description" -> description = description ?: value
        }
        if (name != null && description != null) break
      }
      return LxScriptHeader(name.orEmpty(), description.orEmpty())
    }
  }
}
