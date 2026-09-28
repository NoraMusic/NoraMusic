import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Decode the lyric endpoint's framed zlib body before it enters text caching.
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
  decoder.add(bytes.sublist(boundary + 4));
  decoder.close();
  var decoded = output.bytes.takeBytes();
  if (fields.contains('lrcx=1')) {
    decoded = base64Decode(ascii.decode(decoded).trim());
    const mask = [121, 101, 101, 108, 105, 111, 110];
    for (var i = 0; i < decoded.length; i++) {
      decoded[i] ^= mask[i % mask.length];
    }
  }
  return jsonEncode({'lrc': utf8.decode(decoded)});
}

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

final class _BoundedLyricSink implements Sink<List<int>> {
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (bytes.length + data.length > 1024 * 1024) {
      throw const FormatException('Lyrics exceed decoded size limit');
    }
    bytes.add(data);
  }

  @override
  void close() {}
}
