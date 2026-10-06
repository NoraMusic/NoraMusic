import 'dart:async';
import 'dart:convert';

import 'package:noramusic/domain/models/app_error.dart';

enum SourceLogLevel { info, warning, error }

/// Untrusted script output is sanitized before entering memory, disk or export.
abstract final class SourceLogRedactor {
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

final class SourceDiagnosticEntry {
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
  late final int storedBytes = utf8.encode(jsonEncode(toJson())).length;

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

  String get text => [
    '${at.toLocal().toIso8601String()} [${level.name}] $stage',
    message,
    if (scriptId != null) '音源：$scriptId',
    if (generation != null) '运行代次：$generation',
    if (elapsedMs != null) '耗时：$elapsedMs ms',
    if (details.isNotEmpty) details,
  ].join('\n');
}

final class SourceDiagnosticsService {
  SourceDiagnosticsService({this.load, this.save, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const maxEntries = 200;
  static const maxBytes = 512 * 1024;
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

  Stream<void> get changes => _changes.stream;
  List<SourceDiagnosticEntry> get entries => List.unmodifiable(_entries);

  static String? validScriptId(Object? value) =>
      value is String && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(value)
      ? value
      : null;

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
            // One damaged row must not discard the remaining diagnostic history.
          }
        }
        _entries.insertAll(0, restored);
      }
      _prune();
      if (document != null) {
        // Persist pruning/redaction as well, so expired rows leave disk.
        _changed();
      } else {
        _notify();
      }
    } catch (_) {
      storageError = '历史日志读取失败，当前日志仍可查看';
      _notify();
    }
  }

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

  /// Records an exception with its type, message and stack trace so failures
  /// from platform channels remain available in Release diagnostics.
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

  List<SourceDiagnosticEntry> select({
    String? scriptId,
    bool errorsOnly = false,
  }) => _entries.reversed
      .where((e) => scriptId == null || e.scriptId == scriptId)
      .where((e) => !errorsOnly || e.level == SourceLogLevel.error)
      .toList(growable: false);

  String export({String? scriptId, bool errorsOnly = false}) => select(
    scriptId: scriptId,
    errorsOnly: errorsOnly,
  ).map((entry) => entry.text).join('\n\n');

  Map<String, dynamic> _document() => {
    'version': 1,
    'entries': _entries.map((entry) => entry.toJson()).toList(),
  };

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

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(flush());
    unawaited(_changes.close());
  }
}
