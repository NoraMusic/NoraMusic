import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_import_quota.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';

void main() {
  const validator = SourceScriptValidator();

  Uint8List bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

  String rejectionReason(Object? error) {
    expect(error, isA<SourceException>());
    final sourceError = (error as SourceException).error;
    expect(sourceError.code, ErrorCodes.sourceImportRejected);
    expect(sourceError.retryable, isFalse);
    return sourceError.fieldErrors['reason']!;
  }

  group('字节与编码门禁', () {
    test('空文件被拒绝', () {
      expect(
        () => validator.validate(bytes: Uint8List(0), pickedFileName: 'a.js'),
        throwsA(
          predicate<Object?>(
            (error) => rejectionReason(error) == 'empty',
          ),
        ),
      );
    });

    test('只有空白字符被拒绝', () {
      expect(
        () => validator.validate(
          bytes: bytesOf('   \n\t  '),
          pickedFileName: 'a.js',
        ),
        throwsA(predicate<Object?>((e) => rejectionReason(e) == 'empty')),
      );
    });

    test('非法 UTF-8 被拒绝，不当作脚本', () {
      expect(
        () => validator.validate(
          bytes: Uint8List.fromList(const [0xFF, 0xFE, 0xFD, 0x41]),
          pickedFileName: 'a.js',
        ),
        throwsA(
          predicate<Object?>(
            (e) => rejectionReason(e) == 'malformedEncoding',
          ),
        ),
      );
    });

    test('HTML 页面被拒绝，不因为 HTTP 200 就当脚本', () {
      for (final html in [
        '<!DOCTYPE html><html><body>not a script</body></html>',
        '<html><head><title>x</title></head></html>',
        '  <html lang="zh"></html>',
      ]) {
        expect(
          () => validator.validate(bytes: bytesOf(html), pickedFileName: 'a.js'),
          throwsA(
            predicate<Object?>(
              (e) => rejectionReason(e) == 'htmlDocument',
            ),
          ),
          reason: html,
        );
      }
    });

    test('9,000,000 字节允许，9,000,001 字节拒绝', () {
      final atLimit = Uint8List(SourceScriptValidator.maxScriptBytes);
      atLimit.setAll(0, utf8.encode('// '));
      expect(
        validator.validate(bytes: atLimit, pickedFileName: 'a.js').byteLength,
        SourceScriptValidator.maxScriptBytes,
      );

      final overLimit = Uint8List(SourceScriptValidator.maxScriptBytes + 1);
      overLimit.setAll(0, utf8.encode('// '));
      expect(
        () => validator.validate(bytes: overLimit, pickedFileName: 'a.js'),
        throwsA(
          predicate<Object?>((e) => rejectionReason(e) == 'tooLarge'),
        ),
      );
    });

    test('超限判定先于编码判定，乱码超长文件报 tooLarge', () {
      final overLimit = Uint8List(SourceScriptValidator.maxScriptBytes + 1);
      overLimit.fillRange(0, overLimit.length, 0xFF);

      expect(
        () => validator.validate(bytes: overLimit, pickedFileName: 'a.js'),
        throwsA(predicate<Object?>((e) => rejectionReason(e) == 'tooLarge')),
      );
    });
  });

  group('头部块注释', () {
    test('提取 name/description/author/homepage/version', () {
      final draft = validator.validate(
        bytes: bytesOf('''
/**
 * @name 受控测试音源
 * @description 仅用于兼容门禁验证
 * @author 测试作者
 * @homepage https://example.invalid/source
 * @version 1.2.3
 */
lx.send(lx.EVENT_NAMES.inited, { sources: {} });
'''),
        pickedFileName: 'fallback-name.js',
      );

      expect(draft.displayName, '受控测试音源');
      expect(draft.description, '仅用于兼容门禁验证');
      expect(draft.author, '测试作者');
      expect(draft.homepage.toString(), 'https://example.invalid/source');
      expect(draft.scriptVersion, '1.2.3');
      expect(draft.displayNameFromFileName, isFalse);
      expect(draft.truncatedFields, isEmpty);
      expect(draft.droppedFields, isEmpty);
    });

    test('UTF-8 BOM 与开头空白不影响头部解析', () {
      final withBom = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('\n\n  /* @name BOM 音源\n @version 2.0.0 */\n'),
      ]);

      final draft = validator.validate(
        bytes: withBom,
        pickedFileName: 'bom.js',
      );

      expect(draft.displayName, 'BOM 音源');
      expect(draft.scriptVersion, '2.0.0');
    });

    test('缺名用文件名，缺版用 unknown', () {
      final draft = validator.validate(
        bytes: bytesOf('/* @author 测试作者 */\nlx.send();'),
        pickedFileName: 'my-source.js',
      );

      expect(draft.displayName, 'my-source');
      expect(draft.displayNameFromFileName, isTrue);
      expect(draft.scriptVersion, SourceRecord.unknownScriptVersion);
      expect(draft.author, '测试作者');
    });

    test('完全没有块注释时仍然可以导入', () {
      final draft = validator.validate(
        bytes: bytesOf('lx.send(lx.EVENT_NAMES.inited, { sources: {} });'),
        pickedFileName: 'plain.js',
      );

      expect(draft.header.isEmpty, isTrue);
      expect(draft.displayName, 'plain');
      expect(draft.scriptVersion, 'unknown');
    });

    test('同名标签只取首次声明', () {
      final draft = validator.validate(
        bytes: bytesOf('/* @name 首个\n * @name 第二个\n */'),
        pickedFileName: 'dup.js',
      );

      expect(draft.displayName, '首个');
    });

    test('不可信元数据按显示长度截断并记录', () {
      final longName = 'n' * 200;
      final longDescription = 'd' * 400;

      final draft = validator.validate(
        bytes: bytesOf('/* @name $longName\n * @description $longDescription\n */'),
        pickedFileName: 'long.js',
      );

      expect(draft.displayName, hasLength(SourceScriptValidator.maxNameLength));
      expect(
        draft.description,
        hasLength(SourceScriptValidator.maxDescriptionLength),
      );
      expect(draft.truncatedFields, {'name', 'description'});
    });
  });

  group('homepage 安全约束', () {
    test('非 HTTP(S) 的 homepage 被丢弃，不拒绝整个脚本', () {
      for (final homepage in [
        'javascript:alert(1)',
        'file:///etc/passwd',
        'content://com.example/x',
        'ftp://example.invalid/a',
      ]) {
        final draft = validator.validate(
          bytes: bytesOf('/* @homepage $homepage */'),
          pickedFileName: 'home.js',
        );
        expect(draft.homepage, isNull, reason: homepage);
        expect(draft.droppedFields, {'homepage'}, reason: homepage);
      }
    });

    test('带凭据或凭据查询参数的 homepage 被丢弃', () {
      final draft = validator.validate(
        bytes: bytesOf('/* @homepage https://user:pass@example.invalid/s */'),
        pickedFileName: 'cred.js',
      );

      expect(draft.homepage, isNull);
      expect(draft.droppedFields, {'homepage'});
    });

    test('合法 HTTPS homepage 保留', () {
      final draft = validator.validate(
        bytes: bytesOf('/* @homepage https://example.invalid/s */'),
        pickedFileName: 'ok.js',
      );

      expect(draft.homepage.toString(), 'https://example.invalid/s');
      expect(draft.droppedFields, isEmpty);
    });
  });

  group('内容身份', () {
    test('SHA-256 覆盖原始字节，已知向量一致', () {
      final draft = validator.validate(
        bytes: bytesOf('abc'),
        pickedFileName: 'abc.js',
      );

      expect(
        draft.scriptSha256,
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(draft.scriptSha256, hasLength(64));
    });

    test('同一内容不同文件名得到相同哈希，不同内容哈希不同', () {
      final first = validator.validate(
        bytes: bytesOf('lx.send();'),
        pickedFileName: 'a.js',
      );
      final second = validator.validate(
        bytes: bytesOf('lx.send();'),
        pickedFileName: 'b.js',
      );
      final third = validator.validate(
        bytes: bytesOf('lx.send(); '),
        pickedFileName: 'a.js',
      );

      expect(first.scriptSha256, second.scriptSha256);
      expect(first.scriptSha256, isNot(third.scriptSha256));
    });

    test('BOM 改变字节因此改变哈希，但显示名可以相同', () {
      final plain = validator.validate(
        bytes: bytesOf('/* @name 同一个 */'),
        pickedFileName: 'a.js',
      );
      final withBom = validator.validate(
        bytes: Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('/* @name 同一个 */')]),
        pickedFileName: 'a.js',
      );

      expect(plain.displayName, withBom.displayName);
      expect(plain.scriptSha256, isNot(withBom.scriptSha256));
    });
  });

  group('文件名兜底', () {
    test('文件名不能携带路径分隔符', () {
      expect(
        () => validator.validate(
          bytes: bytesOf('lx.send();'),
          pickedFileName: '/storage/emulated/0/a.js',
        ),
        throwsA(predicate<Object?>((e) => rejectionReason(e) == 'fileName')),
      );
      expect(
        () => validator.validate(
          bytes: bytesOf('lx.send();'),
          pickedFileName: '   ',
        ),
        throwsA(predicate<Object?>((e) => rejectionReason(e) == 'fileName')),
      );
    });

    test('只有扩展名时拒绝，避免生成空显示名', () {
      expect(
        () => validator.validate(bytes: bytesOf('lx.send();'), pickedFileName: '.js'),
        throwsA(predicate<Object?>((e) => rejectionReason(e) == 'fileName')),
      );
    });

    test('导入类型透传，P1 默认本地文件', () {
      expect(
        validator.validate(bytes: bytesOf('lx.send();'), pickedFileName: 'a.js').importType,
        SourceImportType.localFile,
      );
      expect(
        validator
            .validate(
              bytes: bytesOf('lx.send();'),
              pickedFileName: 'a.js',
              importType: SourceImportType.url,
            )
            .importType,
        SourceImportType.url,
      );
    });
  });

  group('草稿落库', () {
    test('草稿生成 imported 记录，文件名由宿主提供而不是作者路径', () {
      final draft = validator.validate(
        bytes: bytesOf('/* @name 受控测试音源\n * @version 1.0.0 */'),
        pickedFileName: 'authors-name.js',
      );

      final record = draft.toRecord(
        id: SourceScriptId('123e4567-e89b-12d3-a456-426614174000'),
        scriptFileName: 'sources/src-123e4567.js',
        importedAt: DateTime.utc(2026, 9, 25, 10),
      );

      expect(record.runtimeStatus, SourceRuntimeStatus.imported);
      expect(record.isHandshaked, isFalse);
      expect(record.capabilities, isEmpty);
      expect(record.activatedAt, isNull);
      expect(record.scriptFileName, 'sources/src-123e4567.js');
      expect(record.scriptSha256, draft.scriptSha256);
      expect(record.displayName, draft.displayName);
      expect(record.scriptVersion, '1.0.0');
      expect(record.runtimeGeneration, 0);
    });

    test('作者路径不能直接当作私有目录文件名', () {
      final draft = validator.validate(
        bytes: bytesOf('lx.send();'),
        pickedFileName: 'a.js',
      );

      expect(
        () => draft.toRecord(
          id: SourceScriptId('123e4567-e89b-12d3-a456-426614174000'),
          scriptFileName: '/storage/emulated/0/a.js',
          importedAt: DateTime.utc(2026, 9, 25, 10),
        ),
        throwsFormatException,
      );
      expect(
        () => draft.toRecord(
          id: SourceScriptId('123e4567-e89b-12d3-a456-426614174000'),
          scriptFileName: '../../escape.js',
          importedAt: DateTime.utc(2026, 9, 25, 10),
        ),
        throwsFormatException,
      );
    });
  });

  group('导入额度与幂等', () {    const quota = SourceImportQuota();
    final hashA = 'a' * 64;
    final hashB = 'b' * 64;
    final importedAt = DateTime.utc(2026, 9, 25, 10);

    String hex64(int seed) => seed.toRadixString(16).padLeft(2, '0') * 32;

    SourceRecord record(int index) => SourceRecord(
      id: SourceScriptId(
        '${index.toRadixString(16).padLeft(8, '0')}-e89b-12d3-a456-426614174000',
      ),
      displayName: '音源$index',
      scriptSha256: hex64(index),
      scriptFileName: 'src-$index.js',
      importType: SourceImportType.localFile,
      importedAt: importedAt,
    );

    List<SourceRecord> filled(int count) =>
        List.generate(count, (index) => record(index));

    test('19 条时仍可新增', () {
      final decision = quota.decide(
        existing: filled(19),
        scriptSha256: hashA,
        displayName: '新音源',
      );

      expect(decision.outcome, SourceImportOutcome.added);
      expect(decision.consumesQuota, isTrue);
      expect(decision.requiresUserConfirmation, isFalse);
    });

    test('20 条时不再新增', () {
      final decision = quota.decide(
        existing: filled(SourceImportQuota.maxRecords),
        scriptSha256: hashA,
        displayName: '新音源',
      );

      expect(decision.outcome, SourceImportOutcome.quotaExceeded);
      expect(decision.consumesQuota, isFalse);
    });

    test('同哈希在额度已满时仍然幂等命中，不占额度', () {
      final decision = quota.decide(
        existing: filled(SourceImportQuota.maxRecords),
        scriptSha256: hex64(0),
        displayName: '另一个名字',
      );

      expect(decision.outcome, SourceImportOutcome.existingSameHash);
      expect(decision.existing?.displayName, '音源0');
      expect(decision.consumesQuota, isFalse);
    });

    test('同名不同哈希是替换候选，需要用户确认并保留旧文件', () {
      final decision = quota.decide(
        existing: [record(0)],
        scriptSha256: hashB,
        displayName: '音源0',
      );

      expect(decision.outcome, SourceImportOutcome.replaceCandidate);
      expect(decision.conflict?.scriptSha256, hex64(0));
      expect(decision.requiresUserConfirmation, isTrue);
      expect(decision.consumesQuota, isTrue);
    });

    test('剩余槽位不为负', () {
      expect(quota.remainingSlots(0), SourceImportQuota.maxRecords);
      expect(quota.remainingSlots(19), 1);
      expect(quota.remainingSlots(20), 0);
      expect(quota.remainingSlots(25), 0);
    });
  });
}
