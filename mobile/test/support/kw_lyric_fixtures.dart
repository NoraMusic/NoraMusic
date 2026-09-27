import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Uint8List lyricPacket(String text, {bool encoded = true}) {
  var bytes = utf8.encode(text);
  if (encoded) {
    final mask = ascii.encode('yeelion');
    bytes = ascii.encode(
      base64Encode([
        for (var i = 0; i < bytes.length; i++) bytes[i] ^ mask[i % mask.length],
      ]),
    );
  }
  return Uint8List.fromList([
    ...ascii.encode('TP=content\r\nlrcx=${encoded ? 1 : 0}\r\n\r\n'),
    ...zlib.encode(bytes),
  ]);
}
