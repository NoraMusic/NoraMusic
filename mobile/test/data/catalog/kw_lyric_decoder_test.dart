import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_lyric_decoder.dart';

import '../../support/kw_lyric_fixtures.dart';

void main() {
  test('plain and encoded packets decode to the same UTF-8 lyric text', () {
    const text = '[00:01.250]Synthetic \u6b4c\u8bcd\n[00:03.5]Second line';
    for (final encoded in [true, false]) {
      expect(
        jsonDecode(decodeKwLyricBody(lyricPacket(text, encoded: encoded))),
        {'lrc': text},
      );
    }
  });

  test('invalid frames and corrupted zlib are not empty successes', () {
    for (final bytes in [
      ascii.encode('not_valid'),
      ascii.encode('<html>denied</html>'),
      ascii.encode('TP=error\r\nlrcx=1\r\n\r\n'),
      ascii.encode('TP=content\r\nlrcx=1\r\n\r\ninvalid'),
      [
        ...ascii.encode('TP=content\r\nlrcx=1\r\n\r\n'),
        ...zlib.encode([255]),
      ],
    ]) {
      expect(
        () => decodeKwLyricBody(Uint8List.fromList(bytes)),
        throwsFormatException,
      );
    }
  });

  test('inflated lyrics have a bounded size', () {
    expect(
      () => decodeKwLyricBody(
        lyricPacket('x' * (1024 * 1024 + 1), encoded: false),
      ),
      throwsFormatException,
    );
  });
}
