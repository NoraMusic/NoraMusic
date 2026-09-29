package top.mynora.noramusic.lx

/** Sanitizes untrusted script console text before it leaves the sandbox process. */
internal object LxDiagnosticRedactor {
  private val script = Regex("""rawScript|-----BEGIN|(?:function\s*\(|=>\s*\{|lx\.on\s*\()""", RegexOption.IGNORE_CASE)
  private val urls = Regex("""(?:https?|file|content)://[^\s<>"']+""", RegexOption.IGNORE_CASE)
  private val auth = Regex("""(?:Bearer|Basic)\s+\S+""", RegexOption.IGNORE_CASE)
  private val rawData = Regex("""(?:^|\n)\s*(?:(?:log|debug|info|warn|error):\s*)?[\{\[]\s*["\{]""")
  private val fields = Regex(
    """["']?(?:authorization|cookie|set-cookie|password|passwd|token|access[_-]?token|refresh[_-]?token|api[_-]?key|key|secret|signature|sign|卡密|密钥|密码|body|response)["']?\s*[:=：]\s*(?:"[^"]*(?:"|$)|'[^']*(?:'|$)|[^\r\n]*)""",
    RegexOption.IGNORE_CASE,
  )
  private val paths = Regex("""(?:/[A-Za-z0-9_.-]+){2,}|[A-Za-z]:\\[^\r\n]+""")
  private val opaque = Regex("""[A-Za-z0-9_+/=-]{40,}""")
  private val controls = Regex("""[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]""")

  fun clean(value: String): String {
    var text = value.take(16384).replace("\\/", "/")
    if (script.containsMatchIn(text)) return "[脚本或密钥内容已隐藏]"
    if (rawData.containsMatchIn(text)) return "[原始数据内容已隐藏]"
    text = urls.replace(text, "[链接已隐藏]")
    text = auth.replace(text, "[鉴权信息已隐藏]")
    text = fields.replace(text, "[敏感字段已隐藏]")
    text = paths.replace(text, "[路径已隐藏]")
    text = opaque.replace(text, "[长标识已隐藏]")
    text = controls.replace(text, "")
    return if (text.length > 2048) text.take(2048) + "…" else text
  }
}
