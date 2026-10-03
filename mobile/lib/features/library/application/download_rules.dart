import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

final class DownloadRules {
  const DownloadRules({
    this.namePattern = '%t - %s',
    this.basic = true,
    this.cover = true,
    this.lyrics = true,
    this.separateLrc = false,
    this.lyricFormat = '标准LRC歌词',
  });

  final String namePattern;
  final bool basic;
  final bool cover;
  final bool lyrics;
  final bool separateLrc;
  final String lyricFormat;

  bool get needsMetadata => basic || cover || lyrics || separateLrc;

  DownloadRules copyWith({
    String? namePattern,
    bool? basic,
    bool? cover,
    bool? lyrics,
    bool? separateLrc,
    String? lyricFormat,
  }) => DownloadRules(
    namePattern: namePattern ?? this.namePattern,
    basic: basic ?? this.basic,
    cover: cover ?? this.cover,
    lyrics: lyrics ?? this.lyrics,
    separateLrc: separateLrc ?? this.separateLrc,
    lyricFormat: lyricFormat ?? this.lyricFormat,
  );

  factory DownloadRules.fromJson(Map<String, dynamic> json) {
    final rules = DownloadRules(
      namePattern: json['namePattern'] as String? ?? '%t - %s',
      basic: json['basic'] as bool? ?? true,
      cover: json['cover'] as bool? ?? true,
      lyrics: json['lyrics'] as bool? ?? true,
      separateLrc: json['separateLrc'] as bool? ?? false,
      lyricFormat: json['lyricFormat'] as String? ?? '标准LRC歌词',
    );
    validateDownloadPattern(rules.namePattern);
    if (!{'逐字歌词', '标准LRC歌词'}.contains(rules.lyricFormat)) {
      throw const FormatException('Invalid lyric format');
    }
    return rules;
  }

  Map<String, dynamic> toJson() => {
    'namePattern': namePattern,
    'basic': basic,
    'cover': cover,
    'lyrics': lyrics,
    'separateLrc': separateLrc,
    'lyricFormat': lyricFormat,
  };
}

void validateDownloadPattern(String pattern) {
  if (pattern.trim().isEmpty || pattern.length > 120) {
    throw const FormatException('文件名格式不能为空或超过 120 字符');
  }
  for (var i = 0; i < pattern.length; i++) {
    if (pattern[i] != '%') continue;
    if (i + 1 >= pattern.length || !'tsauqd'.contains(pattern[++i])) {
      throw const FormatException('文件名格式包含未知变量');
    }
  }
}

String renderDownloadName(
  String pattern,
  Track track, {
  required String source,
  required String quality,
  required DateTime date,
}) {
  validateDownloadPattern(pattern);
  final values = {
    't': track.title,
    's': track.artists.map((artist) => artist.name).join(', '),
    'a': track.album?.title ?? '未知专辑',
    'u': source,
    'q': quality,
    'd': date.toLocal().toIso8601String().substring(0, 10),
  };
  final expanded = pattern.replaceAllMapped(
    RegExp(r'%[tsauqd]'),
    (match) => values[match.group(0)![1]]!,
  );
  final cleaned = expanded
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f\x7f]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  final limited = StringBuffer();
  var bytes = 0;
  for (final rune in cleaned.runes) {
    final character = String.fromCharCode(rune);
    final width = utf8.encode(character).length;
    if (bytes + width > 180) break;
    limited.write(character);
    bytes += width;
  }
  final name = limited.toString().replaceAll(RegExp(r'[. ]+$'), '');
  return name.isEmpty || name == '.' || name == '..' ? '未命名歌曲' : name;
}

final class DownloadRulesState {
  const DownloadRulesState(this.rules, {this.saving = false, this.error});
  final DownloadRules rules;
  final bool saving;
  final String? error;
}

final downloadRulesProvider =
    NotifierProvider<DownloadRulesController, DownloadRulesState>(
      DownloadRulesController.new,
    );

class DownloadRulesController extends Notifier<DownloadRulesState> {
  static const storageKey = 'download-rules';
  int _revision = 0;

  @override
  DownloadRulesState build() {
    ref.onDispose(() => ++_revision);
    try {
      final json = ref.read(libraryPersistenceProvider).read(storageKey);
      return DownloadRulesState(
        json == null ? const DownloadRules() : DownloadRules.fromJson(json),
      );
    } catch (_) {
      return const DownloadRulesState(
        DownloadRules(),
        error: '下载规则读取失败，请检查本地数据',
      );
    }
  }

  void update(DownloadRules rules) {
    validateDownloadPattern(rules.namePattern);
    final revision = ++_revision;
    state = DownloadRulesState(rules, saving: true);
    final store = ref.read(libraryPersistenceProvider);
    store
        .write(storageKey, rules.toJson())
        .then(
          (_) {
            if (ref.mounted && revision == _revision) {
              state = DownloadRulesState(rules);
            }
          },
          onError: (Object _) {
            if (ref.mounted && revision == _revision) {
              state = DownloadRulesState(
                rules,
                error: '下载规则保存失败，请重试；退出应用可能丢失修改',
              );
            }
          },
        );
  }

  void retry() => update(state.rules);
}
