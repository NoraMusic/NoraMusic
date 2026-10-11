import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 解码酷我歌词接口的分帧 zlib 响应，在进入文本缓存前先还原为 JSON 文本；
/// lrcx=1 时正文还要额外做 base64 + 固定掩码异或混淆。
String decodeKwLyricBody(Uint8List bytes) {
  final boundary = _headerEnd(bytes);
  if (boundary < 0) throw const FormatException('Missing lyric header');
  final header = ascii.decode(bytes.sublist(0, boundary)).toLowerCase();
  final fields = const LineSplitter().convert(header);
  if (fields.first != 'tp=content' ||
      !fields.any((line) => line == 'lrcx=0' || line == 'lrcx=1')) {
    throw const FormatException('Invalid lyric header');
  }
  final output = _BoundedLyricSink();
  final decoder = ZLibDecoder().startChunkedConversion(output);
  // 跳过边界后的 \r\n\r\n 四个分隔字节，正文才是 zlib 流。
  decoder.add(bytes.sublist(boundary + 4));
  decoder.close();
  var decoded = output.bytes.takeBytes();
  if (fields.contains('lrcx=1')) {
    // 酷我对新版歌词做的轻量混淆：base64 还原后按固定 key 循环异或。
    decoded = base64Decode(ascii.decode(decoded).trim());
    const mask = [121, 101, 101, 108, 105, 111, 110];
    for (var i = 0; i < decoded.length; i++) {
      decoded[i] ^= mask[i % mask.length];
    }
  }
  return jsonEncode({'lrc': utf8.decode(decoded)});
}

/// 在前 1KB 内寻找 `\r\n\r\n` 头部结束位置，找不到返回 -1。
int _headerEnd(List<int> bytes) {
  for (var i = 0; i + 3 < bytes.length && i < 1024; i++) {
    if (bytes[i] == 13 &&
        bytes[i + 1] == 10 &&
        bytes[i + 2] == 13 &&
        bytes[i + 3] == 10) {
      return i;
    }
  }
  return -1;
}

/// 带体积上限的解压汇聚器：解码结果超过 1MB 直接拒绝，防止恶意响应撑爆内存。
final class _BoundedLyricSink implements Sink<List<int>> {
  /// 累积解压字节，零拷贝模式。
  final bytes = BytesBuilder(copy: false);

  /// 追加一段解压数据并检查累计上限。
  @override
  void add(List<int> data) {
    if (bytes.length + data.length > 1024 * 1024) {
      throw const FormatException('Lyrics exceed decoded size limit');
    }
    bytes.add(data);
  }

  /// 无需释放资源，空实现。
  @override
  void close() {}
}
