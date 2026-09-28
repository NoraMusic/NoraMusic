import 'dart:convert';

import 'package:noramusic/domain/models/song_key.dart';

enum PayloadCompleteness { complete, partial }

final class ProviderPayload {
  ProviderPayload({
    required this.key,
    required this.fetchedAt,
    required this.completeness,
    required Map<String, dynamic> musicInfo,
  }) : musicInfo = _validatedInfo(key, musicInfo) {
    if (!fetchedAt.isUtc) throw FormatException('Fetched time must be UTC');
    validateSize({
      'schemaVersion': schemaVersion,
      'sourceCode': key.sourceCode.value,
      'remoteSongId': key.remoteSongId,
      'fetchedAt': fetchedAt.toIso8601String(),
      'completeness': completeness.name,
      'musicInfo': this.musicInfo,
    });
  }

  static const schemaVersion = 1;
  static const maxBytes = 64 * 1024;
  static const maxDepth = 12;

  final SongKey key;
  final DateTime fetchedAt;
  final PayloadCompleteness completeness;
  final Map<String, dynamic> musicInfo;

  static void validateSize(Object value) {
    if (utf8.encode(jsonEncode(value)).length > maxBytes) {
      throw FormatException('Provider payload exceeds 64 KiB');
    }
  }

  static Map<String, dynamic> _validatedInfo(
    SongKey key,
    Map<String, dynamic> info,
  ) {
    const rootKeys = {
      'source',
      'songmid',
      'name',
      'singer',
      'meta',
      'hash',
      'strMediaMid',
      'types',
      '_types',
    };
    const metaKeys = {
      'songId',
      'albumName',
      'albumId',
      'qualitys',
      '_qualitys',
      'hash',
      'strMediaMid',
      'albumMid',
      'copyrightId',
      'lrcUrl',
      'mrcUrl',
      'trcUrl',
    };
    const forbidden = {
      'token',
      'cookie',
      'password',
      'secret',
      'apikey',
      'authorization',
      'headers',
      'musicurl',
      'playurl',
      'audiourl',
      'url',
      'typeurl',
      'proto',
      'prototype',
      'constructor',
      'script',
      'sourcecode',
    };
    if (info.keys.any((item) => !rootKeys.contains(item)) ||
        info['source'] != key.sourceCode.value ||
        (info['songmid'] is! String && info['songmid'] is! int) ||
        info['name'] is! String ||
        (info['name'] as String).trim().isEmpty ||
        !((info['singer'] is String &&
                (info['singer'] as String).trim().isNotEmpty) ||
            (info['singer'] is List && (info['singer'] as List).isNotEmpty)) ||
        info['meta'] is! Map<String, dynamic>) {
      throw FormatException('MetadataIncomplete');
    }
    final meta = info['meta'] as Map<String, dynamic>;
    if (meta.keys.any((item) => !metaKeys.contains(item))) {
      throw FormatException('MetadataIncompatible');
    }
    void check(Object? value, int depth) {
      if (depth > maxDepth) throw FormatException('Payload nesting too deep');
      if (value is Map) {
        for (final entry in value.entries) {
          if (entry.key is! String) throw FormatException('Non-JSON key');
          final normalized = (entry.key as String).toLowerCase().replaceAll(
            RegExp(r'[_-]'),
            '',
          );
          if (forbidden.contains(normalized)) {
            throw FormatException('Unsafe payload field');
          }
          check(entry.value, depth + 1);
        }
      } else if (value is List) {
        for (final item in value) {
          check(item, depth + 1);
        }
      } else if (value is num) {
        if (!value.isFinite) throw FormatException('Non-finite JSON number');
      } else if (value != null && value is! String && value is! bool) {
        throw FormatException('Non-JSON value');
      }
    }

    check(info, 0);
    if (info['songmid'].toString() != key.remoteSongId) {
      throw FormatException('Payload belongs to a different song');
    }
    return _deepCopy(info) as Map<String, dynamic>;
  }

  static Object? _deepCopy(Object? value) {
    if (value is Map<String, dynamic>) {
      return Map<String, dynamic>.unmodifiable(
        value.map((key, item) => MapEntry(key, _deepCopy(item))),
      );
    }
    if (value is List) return List.unmodifiable(value.map(_deepCopy));
    return value;
  }
}
