package top.mynora.noramusic.lx

import android.util.Base64
import org.json.JSONObject
import java.security.KeyFactory
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.spec.X509EncodedKeySpec
import org.json.JSONArray
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * `__nm_crypto(op, arg)` 与 `__nm_base64_*` 的宿主实现。
 *
 * 白名单能力：md5 / sha256 / aesEncrypt / aesDecrypt / rsaEncrypt / base64。
 * 编码、模式、padding、IV、密钥格式全部显式声明；不支持的输入抛异常，由
 * [LxRuntimeService] 转成结构化错误回传，绝不允许把裸异常泄漏进 JS。
 *
 * 约定：
 * - md5/sha256 入参是原始字符串（UTF-8），输出小写 hex。
 * - aes 入参是 JSON `{value, key, iv?, mode?}`；key/iv 可为字符串（UTF-8）或
 *   `{data, encoding: utf8|base64|hex}`；mode 默认有 iv 走 CBC、否则 ECB；
 *   padding 固定 PKCS5（=AES 的 PKCS7）；输出 base64(NO_WRAP)。
 *   aesDecrypt 的 value 是 base64 密文，输出 UTF-8 明文。
 * - rsa 入参是 JSON `{value, pem}`；RSA/ECB/PKCS1Padding，pem 为 X509 公钥，
 *   单块加密，超长直接报错（脚本应自行分块）。
 */
internal object LxCrypto {
  private const val HEX = "0123456789abcdef"

  fun crypto(op: String, arg: String?): String = when (op) {
    "md5" -> hexDigest("MD5", arg.orEmpty())
    "sha256" -> hexDigest("SHA-256", arg.orEmpty())
    "aesEncrypt" -> aes(arg, encrypt = true)
    "aesDecrypt" -> aes(arg, encrypt = false)
    "rsaEncrypt" -> rsaEncrypt(arg)
    else -> throw IllegalArgumentException("unsupported crypto op: $op")
  }

  fun base64Encode(value: String): String =
    Base64.encodeToString(value.toByteArray(Charsets.UTF_8), Base64.NO_WRAP)

  fun base64Decode(value: String): String =
    String(Base64.decode(value, Base64.NO_WRAP), Charsets.UTF_8)

  fun base64EncodeBytes(json: String): String =
    Base64.encodeToString(parseByteArray(json), Base64.NO_WRAP)

  fun base64DecodeBytes(value: String): String =
    JSONArray(Base64.decode(value, Base64.NO_WRAP).toString(Charsets.UTF_8)).let { array ->
      buildString {
        append('[')
        for (i in 0 until array.length()) {
          if (i > 0) append(',')
          append(array.getInt(i))
        }
        append(']')
      }
    }

  fun randomBytes(size: Int): String {
    require(size in 0..1_048_576) { "randomBytes size must be an integer between 0 and 1048576" }
    val bytes = ByteArray(size)
    SecureRandom().nextBytes(bytes)
    return Base64.encodeToString(bytes, Base64.NO_WRAP)
  }

  fun aesEncryptBytes(
    dataBase64: String,
    mode: String,
    keyBase64: String,
    ivBase64: String,
  ): String {
    val key = Base64.decode(keyBase64, Base64.NO_WRAP)
    require(key.size == 16) { "AES-128 key must be 16 bytes" }
    val normalizedMode = mode.lowercase()
    val transformation = when (normalizedMode) {
      "aes-128-cbc" -> "AES/CBC/PKCS5Padding"
      "aes-128-ecb" -> "AES/ECB/NoPadding"
      else -> throw IllegalArgumentException("unsupported AES mode: $mode")
    }
    val cipher = Cipher.getInstance(transformation)
    val keySpec = SecretKeySpec(key, "AES")
    if (normalizedMode == "aes-128-cbc") {
      val iv = Base64.decode(ivBase64, Base64.NO_WRAP)
      require(iv.size == 16) { "AES-CBC iv must be 16 bytes" }
      cipher.init(Cipher.ENCRYPT_MODE, keySpec, IvParameterSpec(iv))
    } else {
      val data = Base64.decode(dataBase64, Base64.NO_WRAP)
      require(data.size % 16 == 0) { "AES-ECB input must be a multiple of 16 bytes" }
      cipher.init(Cipher.ENCRYPT_MODE, keySpec)
    }
    return Base64.encodeToString(cipher.doFinal(Base64.decode(dataBase64, Base64.NO_WRAP)), Base64.NO_WRAP)
  }

  fun rsaEncryptBytes(dataBase64: String, pem: String): String {
    val body = pem
      .replace("-----BEGIN PUBLIC KEY-----", "")
      .replace("-----END PUBLIC KEY-----", "")
      .replace("\\s".toRegex(), "")
    require(body.isNotEmpty()) { "rsaEncrypt requires a PEM public key" }
    val publicKey = KeyFactory.getInstance("RSA").generatePublic(
      X509EncodedKeySpec(Base64.decode(body, Base64.NO_WRAP)),
    )
    val cipher = Cipher.getInstance("RSA/ECB/NoPadding")
    cipher.init(Cipher.ENCRYPT_MODE, publicKey)
    val data = Base64.decode(dataBase64, Base64.NO_WRAP)
    val blockSize = (publicKey as java.security.interfaces.RSAPublicKey).modulus.bitLength() / 8
    require(data.size <= blockSize) { "rsaEncrypt input exceeds one RSA block" }
    val padded = ByteArray(blockSize)
    data.copyInto(padded, blockSize - data.size)
    return Base64.encodeToString(cipher.doFinal(padded), Base64.NO_WRAP)
  }

  private fun hexDigest(algorithm: String, input: String): String {
    val digest = MessageDigest.getInstance(algorithm).digest(input.toByteArray(Charsets.UTF_8))
    val out = StringBuilder(digest.size * 2)
    for (b in digest) {
      out.append(HEX[(b.toInt() shr 4) and 0x0F])
      out.append(HEX[b.toInt() and 0x0F])
    }
    return out.toString()
  }

  private fun aes(arg: String?, encrypt: Boolean): String {
    val obj = parseObject(arg)
    val keyBytes = keyBytes(obj.get("key"), "key")
    if (keyBytes.size != 16 && keyBytes.size != 24 && keyBytes.size != 32) {
      throw IllegalArgumentException("AES key must be 16/24/32 bytes, got ${keyBytes.size}")
    }
    val hasIv = obj.has("iv") && !obj.isNull("iv")
    val mode = obj.optString("mode", if (hasIv) "CBC" else "ECB").uppercase()
    if (mode != "CBC" && mode != "ECB") throw IllegalArgumentException("unsupported AES mode: $mode")
    val keySpec = SecretKeySpec(keyBytes, "AES")
    val cipher = Cipher.getInstance("AES/$mode/PKCS5Padding")
    if (mode == "CBC") {
      val ivBytes = keyBytes(obj.get("iv"), "iv")
      if (ivBytes.size != 16) throw IllegalArgumentException("AES-CBC iv must be 16 bytes, got ${ivBytes.size}")
      cipher.init(if (encrypt) Cipher.ENCRYPT_MODE else Cipher.DECRYPT_MODE, keySpec, IvParameterSpec(ivBytes))
    } else {
      cipher.init(if (encrypt) Cipher.ENCRYPT_MODE else Cipher.DECRYPT_MODE, keySpec)
    }
    val value = obj.optString("value", "")
    return if (encrypt) {
      Base64.encodeToString(cipher.doFinal(value.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
    } else {
      val ciphertext = Base64.decode(value, Base64.NO_WRAP)
      String(cipher.doFinal(ciphertext), Charsets.UTF_8)
    }
  }

  private fun rsaEncrypt(arg: String?): String {
    val obj = parseObject(arg)
    val pem = obj.optString("pem", "")
    val body = pem
      .replace("-----BEGIN PUBLIC KEY-----", "")
      .replace("-----END PUBLIC KEY-----", "")
      .replace("\\s".toRegex(), "")
    if (body.isEmpty()) throw IllegalArgumentException("rsaEncrypt requires a PEM public key")
    val keyBytes = try {
      Base64.decode(body, Base64.NO_WRAP)
    } catch (e: IllegalArgumentException) {
      throw IllegalArgumentException("rsaEncrypt pem is not valid base64", e)
    }
    val publicKey = KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(keyBytes))
    val cipher = Cipher.getInstance("RSA/ECB/PKCS1Padding")
    cipher.init(Cipher.ENCRYPT_MODE, publicKey)
    val value = obj.optString("value", "")
    return Base64.encodeToString(cipher.doFinal(value.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
  }

  private fun parseObject(arg: String?): JSONObject {
    if (arg.isNullOrBlank()) throw IllegalArgumentException("crypto argument must be a JSON object")
    return try {
      JSONObject(arg)
    } catch (e: Exception) {
      throw IllegalArgumentException("crypto argument is not valid JSON", e)
    }
  }

  private fun parseByteArray(json: String): ByteArray {
    val array = try {
      JSONArray(json)
    } catch (e: Exception) {
      throw IllegalArgumentException("byte array is not valid JSON", e)
    }
    return ByteArray(array.length()) { index ->
      val value = array.optInt(index, -1)
      require(value in 0..255) { "byte array contains invalid value" }
      value.toByte()
    }
  }

  private fun keyBytes(spec: Any?, field: String): ByteArray = when (spec) {
    null -> throw IllegalArgumentException("missing crypto $field")
    is String -> spec.toByteArray(Charsets.UTF_8)
    is JSONObject -> {
      val data = spec.optString("data", "")
      when (spec.optString("encoding", "utf8").lowercase()) {
        "utf8" -> data.toByteArray(Charsets.UTF_8)
        "base64" -> Base64.decode(data, Base64.NO_WRAP)
        "hex" -> hexToBytes(data, field)
        else -> throw IllegalArgumentException("unsupported $field encoding")
      }
    }
    else -> throw IllegalArgumentException("invalid crypto $field spec")
  }

  private fun hexToBytes(hex: String, field: String): ByteArray {
    if (hex.length % 2 != 0) throw IllegalArgumentException("$field hex must have even length")
    val out = ByteArray(hex.length / 2)
    for (i in out.indices) {
      val hi = Character.digit(hex[i * 2], 16)
      val lo = Character.digit(hex[i * 2 + 1], 16)
      if (hi < 0 || lo < 0) throw IllegalArgumentException("$field hex contains non-hex char")
      out[i] = ((hi shl 4) or lo).toByte()
    }
    return out
  }
}
