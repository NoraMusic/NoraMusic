import 'dart:convert';

import 'package:noramusic/domain/models/song_key.dart';

/// 平台原始元数据的完整度：字段齐全或仅有部分可用信息。
enum PayloadCompleteness { complete, partial }

/// 平台返回的原始曲目信息载荷（musicInfo）：保留来源平台字段供后续解析与匹配，
/// 但强制通过白名单/黑名单校验，禁止携带 Token、播放 URL 等敏感或危险键。
final class ProviderPayload {
  /// 创建平台载荷；[fetchedAt] 须为 UTC，载荷内容须经结构校验且总大小不超过限制。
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

  /// 载荷结构版本号。
  static const schemaVersion = 1;
  /// 序列化后的最大字节数（64 KiB）。
  static const maxBytes = 64 * 1024;
  /// 允许的最大嵌套深度。
  static const maxDepth = 12;

  final SongKey key;
  final DateTime fetchedAt;
  final PayloadCompleteness completeness;
  final Map<String, dynamic> musicInfo;

  /// 校验 [value] 的 JSON 序列化字节数不超过 [maxBytes]。
  static void validateSize(Object value) {
    if (utf8.encode(jsonEncode(value)).length > maxBytes) {
      throw FormatException('Provider payload exceeds 64 KiB');
    }
  }

  /// 按平台字段白名单校验 [info] 结构，递归拒绝危险键（Token、播放 URL、原型链等）、
  /// 非 JSON 值与超深嵌套，确认 songmid 与 [key] 匹配，最后返回深拷贝。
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
    /// 递归校验每个键名与取值：拒绝超深、非字符串键、禁用键与非 JSON 值。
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

  /// 递归构造 [value] 的不可变深拷贝，隔离外部对载荷的修改。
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
