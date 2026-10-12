import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';

final jsonPlaylistImportProvider = Provider<JsonPlaylistImportService>(
  (_) => const JsonPlaylistImportService(),
);

class JsonPlaylistImportError implements Exception {
  const JsonPlaylistImportError(this.message);
  final String message;
  @override
  String toString() => message;
}

class JsonPlaylistIssue {
  const JsonPlaylistIssue({required this.playlist, required this.index, required this.message});
  final String playlist;
  final int index;
  final String message;
}

class JsonImportedPlaylist {
  const JsonImportedPlaylist({required this.id, required this.title, required this.tracks, required this.fingerprint});
  final String id;
  final String title;
  final List<Track> tracks;
  final String fingerprint;
}

class JsonPlaylistImportResult {
  const JsonPlaylistImportResult({required this.playlists, required this.issues, required this.rawTrackCount});
  final List<JsonImportedPlaylist> playlists;
  final List<JsonPlaylistIssue> issues;
  final int rawTrackCount;
  int get validTrackCount => playlists.fold(0, (sum, item) => sum + item.tracks.length);
}

class JsonImportSaveSummary {
  const JsonImportSaveSummary({required this.added, required this.skipped});
  final int added;
  final int skipped;
}

class JsonPlaylistImportService {
  const JsonPlaylistImportService();
  static const maxBytes = 10 * 1024 * 1024;

  Future<PlatformFile?> pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      // 允许无扩展名的 lx_list 文件；解析器仍会严格校验 JSON 结构。
      type: FileType.any,
      withData: true,
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if ((file.size) > maxBytes) throw const JsonPlaylistImportError('JSON 文件不能超过 10 MB');
    return file;
  }

  Future<JsonPlaylistImportResult> parseFile(PlatformFile file) async {
    final bytes = <int>[];
    if (file.readStream case final stream?) {
      await for (final chunk in stream) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) throw const JsonPlaylistImportError('JSON 文件不能超过 10 MB');
      }
    } else if (file.bytes != null) {
      bytes.addAll(file.bytes!);
    } else {
      throw const JsonPlaylistImportError('无法读取所选文件');
    }
    return parseBytes(bytes);
  }

  JsonPlaylistImportResult parseBytes(List<int> bytes) {
    if (bytes.length > maxBytes) throw const JsonPlaylistImportError('JSON 文件不能超过 10 MB');
    final text = _decodeUtf8(bytes);
    final root = _decode(text);
    if (root case {'type': 'playList_v2', 'data': final List data}) {
      return _parsePlaylists(data);
    }
    throw const JsonPlaylistImportError('文件格式不正确：顶层必须是 type 为 playList_v2 的 JSON');
  }

  Object? _decode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      throw const JsonPlaylistImportError('JSON 语法错误：请使用英文引号，不要写注释或尾随逗号');
    }
  }

  String _decodeUtf8(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false).replaceFirst('\ufeff', '');
    } on FormatException {
      throw const JsonPlaylistImportError('文件不是有效的 UTF-8 文本');
    }
  }

  JsonPlaylistImportResult _parsePlaylists(List data) {
    final imported = <JsonImportedPlaylist>[];
    final issues = <JsonPlaylistIssue>[];
    var raw = 0;
    for (var p = 0; p < data.length; p++) {
      final value = data[p];
      if (value is! Map) {
        issues.add(JsonPlaylistIssue(playlist: '第 ${p + 1} 个歌单', index: 0, message: '歌单必须是对象'));
        continue;
      }
      final name = _text(value['name']);
      final title = name == 'list__name_default' ? '默认歌单' : name == 'list__name_love' ? '我的收藏' : name;
      final list = value['list'];
      if (title.isEmpty || list is! List) {
        issues.add(JsonPlaylistIssue(playlist: title.isEmpty ? '第 ${p + 1} 个歌单' : title, index: 0, message: '缺少 name 或 list 字段'));
        continue;
      }
      final tracks = <Track>[];
      final canonical = <Map<String, Object?>>[];
      for (var i = 0; i < list.length; i++) {
        raw++;
        try {
          final parsed = _track(list[i]);
          tracks.add(parsed);
          canonical.add({'key': parsed.key.toString(), 'title': parsed.title, 'artists': parsed.artists.map((a) => a.name).toList(), 'album': parsed.album?.title, 'duration': parsed.duration?.inMilliseconds, 'cover': parsed.coverUrl?.toString(), 'quality': parsed.qualityHints.map((q) => q.name).toList()});
        } on JsonPlaylistImportError catch (error) {
          issues.add(JsonPlaylistIssue(playlist: title, index: i + 1, message: error.message));
        } catch (_) {
          issues.add(JsonPlaylistIssue(playlist: title, index: i + 1, message: '歌曲字段无法识别'));
        }
      }
      if (tracks.isEmpty) continue;
      final fingerprint = sha256.convert(utf8.encode(jsonEncode({'id': _text(value['id']), 'title': title, 'tracks': canonical}))).toString();
      imported.add(JsonImportedPlaylist(id: _text(value['id']), title: title, tracks: List.unmodifiable(tracks), fingerprint: fingerprint));
    }
    return JsonPlaylistImportResult(playlists: List.unmodifiable(imported), issues: List.unmodifiable(issues), rawTrackCount: raw);
  }

  Track _track(Object? raw) {
    if (raw is! Map) throw const JsonPlaylistImportError('歌曲必须是对象');
    final source = _text(raw['source']);
    if (!{'kw', 'kg', 'tx', 'wy', 'mg'}.contains(source)) throw JsonPlaylistImportError('不支持的来源：$source');
    final name = _text(raw['name']);
    final singer = _text(raw['singer']);
    final meta = raw['meta'];
    if (name.isEmpty || singer.isEmpty || meta is! Map) throw const JsonPlaylistImportError('缺少 name、singer 或 meta');
    final m = Map<String, dynamic>.from(meta);
    final id = source == 'kg' ? _text(m['hash']) : _text(m['songId']);
    if (id.isEmpty) throw JsonPlaylistImportError(source == 'kg' ? '缺少 meta.hash' : '缺少 meta.songId');
    if (source == 'mg' && _text(m['copyrightId']).isEmpty) throw const JsonPlaylistImportError('咪咕歌曲缺少 meta.copyrightId');
    final qualitys = <Map<String, dynamic>>[];
    final rawQualitys = m['qualitys'];
    if (rawQualitys is List) {
      for (final item in rawQualitys) {
        if (item is Map && _text(item['type']).isNotEmpty) qualitys.add({'type': _text(item['type']), if (_text(item['hash']).isNotEmpty) 'hash': _text(item['hash']), if (item['size'] != null) 'size': item['size']});
      }
    }
    final hints = <AudioQuality>{};
    for (final item in qualitys) {
      switch (item['type']) { case '128k': hints.add(AudioQuality.standard); case '320k': hints.add(AudioQuality.high); case 'flac': hints.add(AudioQuality.lossless); case 'flac24bit': hints.add(AudioQuality.hires); }
    }
    final duration = _duration(raw['interval']);
    final album = _text(m['albumName']);
    final cover = _text(m['picUrl']);
    final metaOut = <String, dynamic>{'songId': m['songId'] ?? id, 'albumName': album, 'albumId': m['albumId'] ?? '', 'qualitys': qualitys, '_qualitys': {for (final q in qualitys) q['type'] as String: q}};
    for (final key in ['hash', 'strMediaMid', 'copyrightId', 'lrcUrl']) { if (m[key] != null && _text(m[key]).isNotEmpty) metaOut[key] = m[key]; }
    return makeTrack(source: SourceCode(source), id: id, title: name, artists: [ArtistRef(name: singer, sourceCode: SourceCode(source))], album: album, albumId: m['albumId'], cover: cover, durationMs: duration?.inMilliseconds, meta: metaOut, qualitys: qualitys, qualities: hints.toList());
  }

  Duration? _duration(Object? value) {
    final text = _text(value);
    final parts = text.split(':');
    if (parts.length != 2) return null;
    final minutes = int.tryParse(parts[0]);
    final seconds = int.tryParse(parts[1]);
    return minutes == null || seconds == null || seconds > 59 ? null : Duration(minutes: minutes, seconds: seconds);
  }

  String _text(Object? value) => value?.toString().trim() ?? '';
}
