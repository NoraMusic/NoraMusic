import 'dart:async';
import 'dart:convert';

import 'package:noramusic/domain/models/app_error.dart';

/// 音源诊断日志级别。
enum SourceLogLevel { info, warning, error }

/// 不可信的脚本输出在进入内存、磁盘或导出前必须先经过脱敏。
abstract final class SourceLogRedactor {
  /// 清洗一段文本：整体隐藏疑似脚本原文与原始 JSON，替换链接、鉴权头、
  /// 敏感键值、路径与长标识，剔除控制字符，并截断到 [limit]。
  static String clean(String value, {int limit = 2048}) {
    var text = value.length > 16384 ? value.substring(0, 16384) : value;
    text = text.replaceAll(r'\/', '/');
    if (RegExp(
      r'rawScript|-----BEGIN|(?:function\s*\(|=>\s*\{|lx\.on\s*\()',
      caseSensitive: false,
    ).hasMatch(text)) {
      return '[脚本或密钥内容已隐藏]';
    }
    if (RegExp(
      r'''(?:^|\n)\s*(?:(?:log|debug|info|warn|error):\s*)?[\{\[]\s*["\{]''',
    ).hasMatch(text)) {
      return '[原始数据内容已隐藏]';
    }
    text = text.replaceAll(
      RegExp(r'''(?:https?|file|content)://[^\s<>"']+''', caseSensitive: false),
      '[链接已隐藏]',
    );
    text = text.replaceAll(
      RegExp(r'(?:Bearer|Basic)\s+\S+', caseSensitive: false),
      '[鉴权信息已隐藏]',
    );
    text = text.replaceAll(
      RegExp(
        r'''["']?(?:authorization|cookie|set-cookie|password|passwd|token|access[_-]?token|refresh[_-]?token|api[_-]?key|key|secret|signature|sign|卡密|密钥|密码|body|response)["']?\s*[:=：]\s*(?:"[^"]*(?:"|$)|'[^']*(?:'|$)|[^\r\n]*)''',
        caseSensitive: false,
      ),
      '[敏感字段已隐藏]',
    );
    text = text.replaceAll(
      RegExp(r'(?:/[A-Za-z0-9_.-]+){2,}|[A-Za-z]:\\[^\r\n]+'),
      '[路径已隐藏]',
    );
    text = text.replaceAll(RegExp(r'[A-Za-z0-9_+/=-]{40,}'), '[长标识已隐藏]');
    text = text.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]'), '');
    return text.length <= limit ? text : '${text.substring(0, limit)}…';
  }
}

/// 一条已脱敏的诊断日志记录。
final class SourceDiagnosticEntry {
  /// 创建诊断记录；文本字段应已在写入前经过 [SourceLogRedactor.clean]。
  SourceDiagnosticEntry({
    required this.id,
    required this.at,
    required this.level,
    required this.stage,
    required this.message,
    this.details = '',
    this.scriptId,
    this.generation,
    this.elapsedMs,
  });

  final String id;
  final DateTime at;
  final SourceLogLevel level;
  final String stage;
  final String message;
  final String details;
  final String? scriptId;
  final int? generation;
  final int? elapsedMs;
  /// 序列化后占用的字节数，用于按容量裁剪日志。
  late final int storedBytes = utf8.encode(jsonEncode(toJson())).length;

  /// 转为可持久化的 JSON 结构。
  Map<String, dynamic> toJson() => {
    'id': id,
    'at': at.toIso8601String(),
    'level': level.name,
    'stage': stage,
    'message': message,
    'details': details,
    if (scriptId != null) 'scriptId': scriptId,
    if (generation != null) 'generation': generation,
    if (elapsedMs != null) 'elapsedMs': elapsedMs,
  };

  /// 从 JSON 恢复记录：先校验身份格式，再对文本字段二次脱敏，
  /// 防止历史脏数据绕过写入时的清洗。
  static SourceDiagnosticEntry fromJson(Map<String, dynamic> json) {
    if (json['id'] is! String ||
        !RegExp(r'^\d+-\d+$').hasMatch(json['id'] as String)) {
      throw const FormatException('Invalid diagnostic identity');
    }
    return SourceDiagnosticEntry(
      id: json['id'] as String,
      at: DateTime.parse(json['at'] as String).toUtc(),
      level: SourceLogLevel.values.byName(json['level'] as String),
      stage: SourceLogRedactor.clean(json['stage'] as String, limit: 60),
      message: SourceLogRedactor.clean(json['message'] as String, limit: 500),
      details: SourceLogRedactor.clean(json['details'] as String? ?? ''),
      scriptId: SourceDiagnosticsService.validScriptId(json['scriptId']),
      generation: json['generation'] as int?,
      elapsedMs: json['elapsedMs'] as int?,
    );
  }

  /// 面向导出与复制的多行文本视图。
  String get text => [
    '${at.toLocal().toIso8601String()} [${level.name}] $stage',
    message,
    if (scriptId != null) '音源：$scriptId',
    if (generation != null) '运行代次：$generation',
    if (elapsedMs != null) '耗时：$elapsedMs ms',
    if (details.isNotEmpty) details,
  ].join('\n');
}

/// 音源诊断日志服务：内存环形缓存 + 保留期裁剪 + 去抖持久化，
/// 供设置页查看、筛选与导出；所有写入内容统一脱敏。
final class SourceDiagnosticsService {
  /// 创建服务；[load] / [save] 为可选持久化钩子，[now] 便于测试注入时钟。
  SourceDiagnosticsService({this.load, this.save, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// 保留的最大条目数。
  static const maxEntries = 200;
  /// 持久化文档的字节上限。
  static const maxBytes = 512 * 1024;
  /// 日志保留时长。
  static const retention = Duration(days: 7);
  final Future<Map<String, dynamic>?> Function()? load;
  final Future<void> Function(Map<String, dynamic>)? save;
  final DateTime Function() _now;
  final _changes = StreamController<void>.broadcast();
  final _entries = <SourceDiagnosticEntry>[];
  final _clearedScripts = <String>{};
  bool _clearedAll = false;
  bool _disposed = false;
  bool _dirty = false;
  int _sequence = 0;
  Timer? _saveTimer;
  Future<void>? _initializing;
  Future<void>? _writing;
  String? storageError;

  /// 列表变化通知流，供 UI 监听刷新。
  Stream<void> get changes => _changes.stream;
  /// 按时间升序的全部条目（不可变视图）。
  List<SourceDiagnosticEntry> get entries => List.unmodifiable(_entries);

  /// 校验脚本 ID 形态（36 位 UUID 字符集）；非法返回 null，
  /// 防止任意文本注入日志标识字段。
  static String? validScriptId(Object? value) =>
      value is String && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(value)
      ? value
      : null;

  /// 惰性恢复历史日志；重复调用共享同一次初始化。
  Future<void> initialize() => _initializing ??= _restore();

  Future<void> _restore() async {
    try {
      final document = await load?.call();
      if (!_clearedAll && document != null && document['version'] == 1) {
        final restored = <SourceDiagnosticEntry>[];
        for (final raw in (document['entries'] as List).take(maxEntries)) {
          try {
            final entry = SourceDiagnosticEntry.fromJson(
              Map<String, dynamic>.from(raw as Map),
            );
            if (!_clearedScripts.contains(entry.scriptId)) restored.add(entry);
          } catch (_) {
            // 单条损坏的记录不应导致剩余诊断历史整体丢弃。
          }
        }
        _entries.insertAll(0, restored);
      }
      _prune();
      if (document != null) {
        // 裁剪与脱敏结果也要落盘，让过期记录真正离开磁盘。
        _changed();
      } else {
        _notify();
      }
    } catch (_) {
      storageError = '历史日志读取失败，当前日志仍可查看';
      _notify();
    }
  }

  /// 记录一条诊断：所有文本写入前统一脱敏；携带结构化 [error] 时
  /// 自动升级为 error 级并把错误详情并入 details。
  void record(
    String stage,
    String message, {
    SourceLogLevel level = SourceLogLevel.info,
    String details = '',
    String? scriptId,
    int? generation,
    int? elapsedMs,
    AppError? error,
  }) {
    if (_disposed) return;
    final at = _now().toUtc();
    _entries.add(
      SourceDiagnosticEntry(
        id: '${at.microsecondsSinceEpoch}-${++_sequence}',
        at: at,
        level: error == null ? level : SourceLogLevel.error,
        stage: SourceLogRedactor.clean(stage, limit: 60),
        message: SourceLogRedactor.clean(message, limit: 500),
        details: SourceLogRedactor.clean(
          [
            if (details.isNotEmpty) details,
            if (error != null) errorDetails(error),
          ].join('\n'),
        ),
        scriptId: validScriptId(scriptId),
        generation: generation,
        elapsedMs: elapsedMs,
      ),
    );
    _prune();
    _changed();
  }

  /// 记录异常的类型、信息与堆栈，让平台通道故障在 Release 诊断中仍然可查。
  void recordException(
    String stage,
    String message,
    Object error, {
    StackTrace? stackTrace,
    String details = '',
    String? scriptId,
    int? generation,
    int? elapsedMs,
  }) {
    record(
      stage,
      message,
      level: SourceLogLevel.error,
      details: [
        if (details.isNotEmpty) details,
        '异常类型：${error.runtimeType}',
        '异常信息：$error',
        if (stackTrace != null) 'Dart 堆栈：$stackTrace',
      ].join('\n'),
      scriptId: scriptId,
      generation: generation,
      elapsedMs: elapsedMs,
    );
  }

  /// 把 [AppError] 渲染为已脱敏的多行详情，供 details 字段复用。
  static String errorDetails(AppError error) => SourceLogRedactor.clean(
    [
      '错误代码：${error.code}',
      '错误说明：${error.message}',
      '错误类型：${error.kind.name}',
      '可重试：${error.retryable ? '是' : '否'}',
      if (error.cause != null) '原因：${error.cause}',
      for (final field in error.fieldErrors.entries)
        '${field.key}: ${field.value}',
    ].join('\n'),
  );

  /// 清空日志：不带 [scriptId] 时全清；按脚本清除会记住标记，
  /// 恢复历史时跳过对应脚本的旧记录。
  void clear({String? scriptId}) {
    if (_disposed) return;
    if (scriptId == null) {
      _clearedAll = true;
      _entries.clear();
    } else {
      _clearedScripts.add(scriptId);
      _entries.removeWhere((entry) => entry.scriptId == scriptId);
    }
    _changed();
  }

  /// 倒序筛选条目（最新在前），可按脚本与仅错误过滤。
  List<SourceDiagnosticEntry> select({
    String? scriptId,
    bool errorsOnly = false,
  }) => _entries.reversed
      .where((e) => scriptId == null || e.scriptId == scriptId)
      .where((e) => !errorsOnly || e.level == SourceLogLevel.error)
      .toList(growable: false);

  /// 把筛选结果导出为可复制的纯文本。
  String export({String? scriptId, bool errorsOnly = false}) => select(
    scriptId: scriptId,
    errorsOnly: errorsOnly,
  ).map((entry) => entry.text).join('\n\n');

  Map<String, dynamic> _document() => {
    'version': 1,
    'entries': _entries.map((entry) => entry.toJson()).toList(),
  };

  /// 按保留期、条数与字节三重上限裁剪，超限先丢最旧记录。
  void _prune() {
    final oldest = _now().toUtc().subtract(retention);
    _entries.removeWhere((entry) => entry.at.isBefore(oldest));
    _entries.sort((a, b) => a.at.compareTo(b.at));
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    var bytes =
        32 + _entries.fold<int>(0, (sum, entry) => sum + entry.storedBytes + 1);
    while (_entries.isNotEmpty && bytes > maxBytes) {
      bytes -= _entries.removeAt(0).storedBytes + 1;
    }
  }

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  /// 通知 UI 变化并调度 500ms 去抖落盘，避免高频日志逐条写盘。
  void _changed() {
    _notify();
    _dirty = true;
    if (!_disposed && save != null && _saveTimer == null) {
      _saveTimer = Timer(const Duration(milliseconds: 500), () {
        _saveTimer = null;
        unawaited(flush());
      });
    }
  }

  /// 强制落盘：与进行中的写操作串行，写入期间新产生的变更在完成后补一轮，
  /// 保证 flush 返回后磁盘不早于内存。
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await initialize();
    if (_writing != null) {
      await _writing;
      if (_dirty) await flush();
      return;
    }
    if (!_dirty || save == null) return;
    _writing = _persist();
    await _writing;
    _writing = null;
  }

  /// 循环写盘直到无脏数据；失败时记录 storageError 并放弃本轮，
  /// 待下一次变更再试。
  Future<void> _persist() async {
    while (_dirty) {
      _dirty = false;
      try {
        await save!(_document());
        storageError = null;
      } catch (_) {
        storageError = '日志保存失败，当前日志仍可复制';
        _notify();
        return;
      }
    }
  }

  /// 释放服务：先落盘再关闭通知流；之后 record 静默忽略。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(flush());
    unawaited(_changes.close());
  }
}
