import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/library/application/json_playlist_import.dart';

void main() {
  const service = JsonPlaylistImportService();

  test('imports all supported platforms including Kuwo', () {
    const identifiers = {
      'kw': {'songId': '10001'},
      'kg': {'songId': 10002, 'hash': '0123456789ABCDEF0123456789ABCDEF'},
      'tx': {'songId': '001ExampleMid', 'strMediaMid': '001ExampleMedia'},
      'wy': {'songId': 10004},
      'mg': {'songId': '10005', 'copyrightId': '60000000001'},
    };
    final result = service.parseBytes(
      utf8.encode(
        jsonEncode({
          'type': 'playList_v2',
          'data': [
            {
              'id': 'mixed',
              'name': '混合来源',
              'list': [
                for (final entry in identifiers.entries)
                  {
                    'name': '测试歌曲',
                    'singer': '测试歌手',
                    'source': entry.key,
                    'interval': '04:21',
                    'meta': {
                      ...entry.value,
                      'picUrl':
                          'http://img1.kwcdn.kuwo.cn/star/albumcover/test.jpg',
                      'qualitys': [
                        {'type': '320k', 'size': '9.99Mb'},
                      ],
                    },
                  },
              ],
            },
          ],
        }),
      ),
    );

    expect(result.issues, isEmpty);
    expect(result.validTrackCount, 5);
    final tracks = result.playlists.single.tracks;
    expect(tracks.map((track) => track.key.sourceCode.value), identifiers.keys);
    final kuwo = tracks.first;
    expect(kuwo.sourceLabel, '酷我');
    expect(kuwo.key.remoteSongId, '10001');
    expect(kuwo.duration, const Duration(minutes: 4, seconds: 21));
    expect(kuwo.providerPayload!.musicInfo['source'], 'kw');
    expect(kuwo.providerPayload!.musicInfo['songmid'], '10001');
  });

  test('parses playList_v2 with multiple sources and BOM', () {
    final bytes = utf8.encode(
      '﻿${jsonEncode({
        'type': 'playList_v2',
        'data': [
          {
            'id': 'a',
            'name': 'list__name_default',
            'list': [
              {
                'name': '网易歌',
                'singer': '歌手',
                'source': 'wy',
                'interval': '03:01',
                'meta': {'songId': 1, 'albumName': '专辑'},
              },
              {
                'name': '坏歌',
                'singer': '',
                'source': 'wy',
                'meta': {'songId': 2},
              },
            ],
          },
          {
            'id': 'b',
            'name': '酷狗',
            'list': [
              {
                'name': '酷狗歌',
                'singer': '歌手',
                'source': 'kg',
                'meta': {'songId': 3, 'hash': 'ABC'},
              },
            ],
          },
        ],
      })}',
    );
    final result = service.parseBytes(bytes);

    expect(result.playlists.map((item) => item.title), ['默认歌单', '酷狗']);
    expect(result.validTrackCount, 2);
    expect(result.issues, hasLength(1));
    expect(result.playlists.first.tracks.first.key.remoteSongId, '1');
    expect(result.playlists[1].tracks.first.key.sourceCode.value, 'kg');
  });

  test('rejects malformed top-level JSON', () {
    expect(
      () => service.parseBytes(utf8.encode('{"type":"other"}')),
      throwsA(isA<JsonPlaylistImportError>()),
    );
  });

  test('rejects files over ten megabytes', () {
    expect(
      () => service.parseBytes(
        List<int>.filled(JsonPlaylistImportService.maxBytes + 1, 32),
      ),
      throwsA(isA<JsonPlaylistImportError>()),
    );
  });
}
