import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 用户配置的下载规则：文件命名格式与要写入的元数据项开关。
final class DownloadRules {
  /// 使用给定规则构造下载配置；命名格式默认“标题 - 艺人”。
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

  /// 只要任一元数据开关打开，下载流程就需要额外请求并写入元数据。
  bool get needsMetadata => basic || cover || lyrics || separateLrc;

  /// 返回替换了部分字段的副本，用于编辑表单逐项更新规则。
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

  /// 从持久化 JSON 恢复规则；缺失字段回退到默认值，并重新校验命名格式与歌词格式。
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

  /// 序列化为持久化 JSON。
  Map<String, dynamic> toJson() => {
    'namePattern': namePattern,
    'basic': basic,
    'cover': cover,
    'lyrics': lyrics,
    'separateLrc': separateLrc,
    'lyricFormat': lyricFormat,
  };
}

/// 校验下载命名格式：非空、不超 120 字符，且 % 变量只能取自 t/s/a/u/q/d。
///
/// 在保存规则和渲染文件名前都会调用，提前拒绝未知变量，避免非法格式推迟到写盘时才报错。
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

/// 按命名格式渲染下载文件名。
///
/// 展开 %t/%s/%a/%u/%q/%d 变量后，替换文件系统非法字符并压缩空白；
/// 按 UTF-8 字节数截断到 180 字节以内以兼容各文件系统上限，
/// 结果为空或只剩点号时回退为“未命名歌曲”。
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

/// 下载规则界面的视图状态：当前规则、是否保存中、以及最近一次错误。
final class DownloadRulesState {
  /// 用规则与可选的保存中/错误信息构造状态。
  const DownloadRulesState(this.rules, {this.saving = false, this.error});
  final DownloadRules rules;
  final bool saving;
  final String? error;
}

/// 下载规则全局 provider，供设置页与下载流程共享同一份规则。
final downloadRulesProvider =
    NotifierProvider<DownloadRulesController, DownloadRulesState>(
      DownloadRulesController.new,
    );

/// 管理下载规则读写与持久化的控制器。
class DownloadRulesController extends Notifier<DownloadRulesState> {
  static const storageKey = 'download-rules';
  // 每次修改/释放递增，用于丢弃迟到的异步保存结果，避免旧写入覆盖新状态。
  int _revision = 0;

  /// 启动时从本地存储恢复规则；读取失败时回退默认值并提示错误。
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

  /// 校验并保存新规则：先置为保存中，异步落盘后按 revision 判断结果是否仍然有效。
  ///
  /// revision 守卫确保控制器被销毁或被更新的写入取代后，
  /// 迟到的成功/失败回调不会覆盖当前状态。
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

  /// 保存失败后重试：用当前规则重新走一遍 update 流程。
  void retry() => update(state.rules);
}
