import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';

void main() {
  final scriptId = SourceScriptId('123e4567-e89b-12d3-a456-426614174000');
  final otherId = SourceScriptId('223e4567-e89b-12d3-a456-426614174000');
  const hash = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
  final importedAt = DateTime.utc(2026, 9, 25, 10);

  final kwMusicUrl = SourceCapability(
    actions: const {'musicUrl'},
    qualities: const {'128k'},
  );

  SourceRecord build({
    SourceScriptId? id,
    String displayName = '受控测试音源',
    String? scriptVersion,
    String sha256 = hash,
    String fileName = 'src-123e4567.js',
    SourceImportType importType = SourceImportType.localFile,
    SourceRuntimeStatus status = SourceRuntimeStatus.imported,
    Map<SourceCode, SourceCapability> capabilities = const {},
    int generation = 0,
    DateTime? activatedAt,
    AppError? error,
  }) => SourceRecord(
    id: id ?? scriptId,
    displayName: displayName,
    scriptVersion: scriptVersion,
    scriptSha256: sha256,
    scriptFileName: fileName,
    importType: importType,
    importedAt: importedAt,
    runtimeStatus: status,
    capabilities: capabilities,
    runtimeGeneration: generation,
    activatedAt: activatedAt,
    error: error,
  );

  group('字段规范化', () {
    test('未声明版本落到 unknown，声明版本保留原文但不作为身份', () {
      expect(build().scriptVersion, SourceRecord.unknownScriptVersion);
      expect(build(scriptVersion: '   ').scriptVersion, 'unknown');
      expect(build(scriptVersion: '1.0.0').scriptVersion, '1.0.0');
    });

    test('显示名去空白并截断到上限', () {
      final long = 'x' * 120;
      final record = build(displayName: '  $long  ');
      expect(record.displayName, hasLength(SourceRecord.maxDisplayNameLength));
    });

    test('相等性只认脚本 UUID，同名同版本不同哈希不是同一条记录', () {
      expect(build(), equals(build(sha256: 'b' * 64)));
      expect(build().hashCode, build().hashCode);
      expect(build(id: otherId), isNot(equals(build())));
    });
  });

  group('构造校验', () {
    test('SHA-256 必须是 64 位小写十六进制', () {
      expect(() => build(sha256: 'a' * 63), throwsFormatException);
      expect(() => build(sha256: 'a' * 65), throwsFormatException);
      expect(() => build(sha256: 'A' * 64), throwsFormatException);
      expect(() => build(sha256: 'g' * 64), throwsFormatException);
      expect(() => build(), returnsNormally);
    });

    test('脚本文件名必须是私有目录相对路径', () {
      expect(() => build(fileName: '/data/user/0/x.js'), throwsFormatException);
      expect(() => build(fileName: '../escape.js'), throwsFormatException);
      expect(() => build(fileName: 'a/../../b.js'), throwsFormatException);
      expect(() => build(fileName: r'private\x.js'), throwsFormatException);
      expect(() => build(fileName: 'a//b.js'), throwsFormatException);
      expect(() => build(fileName: ''), throwsFormatException);
      expect(() => build(fileName: 'script.txt'), throwsFormatException);
      expect(() => build(fileName: 'sources/script.js'), returnsNormally);
    });

    test('时间戳必须是 UTC', () {
      expect(
        () => SourceRecord(
          id: scriptId,
          displayName: '受控测试音源',
          scriptSha256: hash,
          scriptFileName: 'src.js',
          importType: SourceImportType.localFile,
          importedAt: DateTime(2026, 9, 25, 10),
        ),
        throwsFormatException,
      );
    });

    test('代次不能为负', () {
      expect(() => build(generation: -1), throwsFormatException);
    });

    test('ready 必须记录激活时间并声明能力', () {
      expect(
        () => build(status: SourceRuntimeStatus.ready),
        throwsFormatException,
      );
      expect(
        () => build(
          status: SourceRuntimeStatus.ready,
          activatedAt: importedAt,
        ),
        throwsFormatException,
      );
      expect(
        () => build(
          status: SourceRuntimeStatus.ready,
          activatedAt: importedAt,
          capabilities: {SourceCode.kw: kwMusicUrl},
        ),
        returnsNormally,
      );
    });

    test('failed 必须携带结构化错误', () {
      expect(
        () => build(status: SourceRuntimeStatus.failed),
        throwsFormatException,
      );
      expect(
        () => build(
          status: SourceRuntimeStatus.failed,
          error: AppError(
            code: ErrorCodes.sourceInitFailed,
            message: '握手失败',
            kind: AppErrorKind.validation,
            retryable: false,
          ),
        ),
        returnsNormally,
      );
    });

    test('P1 不允许 URL 导入的脚本声明可解析', () {
      expect(
        () => build(
          importType: SourceImportType.url,
          status: SourceRuntimeStatus.ready,
          activatedAt: importedAt,
          capabilities: {SourceCode.kw: kwMusicUrl},
        ),
        throwsFormatException,
      );
      expect(
        () => build(importType: SourceImportType.url),
        returnsNormally,
      );
    });
  });

  group('进程重启后必须重新握手', () {
    test('数据库里的 ready 恢复后降级为 imported 并清空能力', () {
      final stored = build(
        status: SourceRuntimeStatus.ready,
        activatedAt: importedAt,
        capabilities: {SourceCode.kw: kwMusicUrl},
        generation: 3,
      );

      final restored = stored.demotedForProcessRestart();

      expect(restored.runtimeStatus, SourceRuntimeStatus.imported);
      expect(restored.capabilities, isEmpty);
      expect(restored.activatedAt, isNull);
      expect(restored.isHandshaked, isFalse);
      expect(restored.runtimeGeneration, 3);
      expect(restored.scriptSha256, hash);
      expect(restored.id, scriptId);
    });

    test('failed 记录保留错误，不被重启洗白', () {
      final error = AppError(
        code: ErrorCodes.sourceCrashed,
        message: '进程已终止',
        kind: AppErrorKind.player,
        retryable: true,
      );
      final restored = build(
        status: SourceRuntimeStatus.failed,
        error: error,
      ).demotedForProcessRestart();

      expect(restored.runtimeStatus, SourceRuntimeStatus.failed);
      expect(restored.error?.code, ErrorCodes.sourceCrashed);
    });

    test('已经是 imported 且无能力时不产生新对象', () {
      final record = build();
      expect(identical(record.demotedForProcessRestart(), record), isTrue);
    });
  });
}
