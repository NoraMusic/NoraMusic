import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/features/library/application/local_music.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android writes and reads downloaded tags on a private copy', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final fixture = base64Decode(
      const String.fromEnvironment('NORA_TAG_FIXTURE_BASE64'),
    );
    expect(fixture, isNotEmpty);
    final directory = await Directory.systemTemp.createTemp('nora-tags-');
    const extension = String.fromEnvironment(
      'NORA_TAG_FIXTURE_EXTENSION',
      defaultValue: 'm4a',
    );
    expect({'mp3', 'flac', 'm4a'}, contains(extension));
    final copy = await File(
      '${directory.path}/nora-test.tag-${DateTime.now().microsecondsSinceEpoch}.$extension',
    ).writeAsBytes(fixture);
    try {
      final before = sha256.convert(await copy.readAsBytes());
      final cover = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a5XcAAAAASUVORK5CYII=',
      );
      await const AndroidDownloadTagWriter().write(
        copy,
        title: '测试标题',
        artist: '测试艺人',
        album: '测试专辑',
        lyrics: '[00:01.00]测试歌词',
        cover: cover,
        coverMime: 'image/png',
      );
      expect(sha256.convert(await copy.readAsBytes()), isNot(before));
      final tags = await const AndroidLocalTagReader().read(copy);
      expect(tags!.title, '测试标题');
      expect(tags.artist, '测试艺人');
      expect(tags.album, '测试专辑');
      expect(tags.lyrics, '[00:01.00]测试歌词');
      expect(tags.artwork, cover);
    } finally {
      await directory.delete(recursive: true);
    }
  }, skip: const String.fromEnvironment('NORA_TAG_FIXTURE_BASE64').isEmpty);
}
