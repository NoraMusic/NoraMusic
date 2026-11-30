import CommonCrypto
import CryptoKit
import Foundation
import Security

enum NoraLxCrypto {
  private enum Invalid: Error { case argument, algorithm }

  static func call(_ method: String, values: [Any]) throws -> String {
    func string(_ index: Int) throws -> String {
      guard values.indices.contains(index), let value = values[index] as? String
      else { throw Invalid.argument }
      return value
    }
    switch method {
    case "crypto":
      return try crypto(string(0), argument: string(1))
    case "base64_encode":
      return try Data(string(0).utf8).base64EncodedString()
    case "base64_decode":
      return try String(decoding: base64(string(0)), as: UTF8.self)
    case "base64_encode_bytes":
      let json = try JSONDecoder().decode([UInt8].self, from: Data(string(0).utf8))
      return Data(json).base64EncodedString()
    case "base64_decode_bytes":
      let data = try JSONEncoder().encode(Array(base64(string(0))))
      return String(decoding: data, as: UTF8.self)
    case "aes_encrypt":
      let data = try base64(string(0))
      let key = try base64(string(2))
      let mode = try string(1).lowercased()
      guard key.count == 16 else { throw Invalid.argument }
      switch mode {
      case "aes-128-cbc":
        let iv = try base64(string(3))
        return try aes(data, key: key, iv: iv, encrypt: true, padded: true).base64EncodedString()
      case "aes-128-ecb":
        return try aes(data, key: key, iv: nil, encrypt: true, padded: false).base64EncodedString()
      default:
        throw Invalid.algorithm
      }
    case "rsa_encrypt":
      return try rsa(base64(string(0)), pem: string(1), raw: true).base64EncodedString()
    case "random_bytes":
      guard let count = try Int(string(0)), (0...1_048_576).contains(count)
      else { throw Invalid.argument }
      guard count > 0 else { return "" }
      var data = Data(count: count)
      let status = data.withUnsafeMutableBytes {
        SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!)
      }
      guard status == errSecSuccess else { throw Invalid.argument }
      return data.base64EncodedString()
    default:
      throw Invalid.algorithm
    }
  }

  private static func crypto(_ operation: String, argument: String) throws -> String {
    let input = Data(argument.utf8)
    switch operation {
    case "md5":
      return Insecure.MD5.hash(data: input).map { String(format: "%02x", $0) }.joined()
    case "sha256":
      return SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined()
    case "aesEncrypt", "aesDecrypt", "rsaEncrypt":
      guard let args = try JSONSerialization.jsonObject(with: input) as? [String: Any],
        let value = args["value"] as? String
      else { throw Invalid.argument }
      if operation == "rsaEncrypt" {
        guard let pem = args["pem"] as? String else { throw Invalid.argument }
        return try rsa(Data(value.utf8), pem: pem, raw: false).base64EncodedString()
      }
      let key = try keyBytes(args["key"])
      let hasIV = args["iv"] != nil && !(args["iv"] is NSNull)
      let mode = (args["mode"] as? String ?? (hasIV ? "CBC" : "ECB")).uppercased()
      guard mode == "CBC" || mode == "ECB" else { throw Invalid.algorithm }
      let iv = try mode == "CBC" ? keyBytes(args["iv"]) : nil
      let encrypt = operation == "aesEncrypt"
      let data = try aes(
        encrypt ? Data(value.utf8) : base64(value), key: key, iv: iv, encrypt: encrypt, padded: true
      )
      return encrypt ? data.base64EncodedString() : String(decoding: data, as: UTF8.self)
    default:
      throw Invalid.algorithm
    }
  }

  private static func base64(_ value: String) throws -> Data {
    guard let data = Data(base64Encoded: value.filter { !$0.isWhitespace })
    else { throw Invalid.argument }
    return data
  }

  private static func keyBytes(_ value: Any?) throws -> Data {
    if let value = value as? String { return Data(value.utf8) }
    guard let spec = value as? [String: Any], let text = spec["data"] as? String
    else { throw Invalid.argument }
    switch (spec["encoding"] as? String ?? "utf8").lowercased() {
    case "utf8": return Data(text.utf8)
    case "base64": return try base64(text)
    case "hex":
      let symbols = Array(text.utf8)
      guard symbols.count.isMultiple(of: 2) else { throw Invalid.argument }
      return try Data(
        stride(from: 0, to: symbols.count, by: 2).map { index in
          guard
            let byte = UInt8(String(decoding: symbols[index...index + 1], as: UTF8.self), radix: 16)
          else { throw Invalid.argument }
          return byte
        })
    default: throw Invalid.algorithm
    }
  }

  private static func aes(
    _ data: Data, key: Data, iv: Data?, encrypt: Bool, padded: Bool
  ) throws -> Data {
    guard [16, 24, 32].contains(key.count), iv == nil || iv?.count == 16
    else { throw Invalid.argument }
    let options = (iv == nil ? kCCOptionECBMode : 0) | (padded ? kCCOptionPKCS7Padding : 0)
    let iv = iv ?? Data()
    var result = Data(count: data.count + kCCBlockSizeAES128)
    var written = 0
    let status = result.withUnsafeMutableBytes { output in
      data.withUnsafeBytes { input in
        key.withUnsafeBytes { key in
          iv.withUnsafeBytes { iv in
            CCCrypt(
              CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES),
              CCOptions(options), key.baseAddress, key.count, iv.baseAddress,
              input.baseAddress, input.count, output.baseAddress, output.count, &written)
          }
        }
      }
    }
    guard status == kCCSuccess else { throw Invalid.argument }
    return result.prefix(written)
  }

  private static func rsa(_ data: Data, pem: String, raw: Bool) throws -> Data {
    guard pem.utf8.count < 4096 else { throw Invalid.argument }
    let encoded = pem.replacingOccurrences(of: "-----BEGIN PUBLIC KEY-----", with: "")
      .replacingOccurrences(of: "-----END PUBLIC KEY-----", with: "")
    let publicKey = try rsaKeyBytes(base64(encoded))
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
      kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
    ]
    guard let key = SecKeyCreateWithData(publicKey as CFData, attributes as CFDictionary, nil)
    else { throw Invalid.argument }
    let algorithm: SecKeyAlgorithm = raw ? .rsaEncryptionRaw : .rsaEncryptionPKCS1
    let block = SecKeyGetBlockSize(key)
    guard data.count <= block - (raw ? 0 : 11) else { throw Invalid.argument }
    let input = raw ? Data(count: block - data.count) + data : data
    guard let result = SecKeyCreateEncryptedData(key, algorithm, input as CFData, nil)
    else { throw Invalid.argument }
    return result as Data
  }

  /// Extracts the PKCS#1 key from the SubjectPublicKeyInfo supplied by LX scripts.
  private static func rsaKeyBytes(_ data: Data) throws -> Data {
    func field(_ bytes: [UInt8], offset: inout Int, tag: UInt8) throws -> [UInt8] {
      guard offset + 2 <= bytes.count, bytes[offset] == tag else { throw Invalid.argument }
      var size = Int(bytes[offset + 1])
      offset += 2
      if size > 127 {
        let octets = size & 127
        guard (1...4).contains(octets), offset + octets <= bytes.count else {
          throw Invalid.argument
        }
        size = bytes[offset..<offset + octets].reduce(0) { ($0 << 8) | Int($1) }
        offset += octets
      }
      guard size <= bytes.count - offset else { throw Invalid.argument }
      defer { offset += size }
      return Array(bytes[offset..<offset + size])
    }
    var offset = 0
    let contents = try field(Array(data), offset: &offset, tag: 0x30)
    guard offset == data.count else { throw Invalid.argument }
    offset = 0
    _ = try field(contents, offset: &offset, tag: 0x30)
    let key = try field(contents, offset: &offset, tag: 0x03)
    guard key.first == 0, offset == contents.count else { throw Invalid.argument }
    return Data(key.dropFirst())
  }
}
