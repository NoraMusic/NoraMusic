import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_handshake_parser.dart';

void main() {
  const parser = SourceHandshakeParser();
  final kg = SourceCode('kg');

  String initFailedCode(Object? error) {
    expect(error, isA<SourceException>());
    return (error as SourceException).error.code;
  }

  Map<String, Object?> inited(Map<String, Object?> sources) => {
    'sources': sources,
  };

  Map<String, Object?> declaration({
    List<Object?> actions = const ['musicUrl'],
    List<Object?> qualities = const ['128k'],
    String type = 'music',
  }) => {'type': type, 'actions': actions, 'qualitys': qualities};

  group('正常握手', () {
    test('kw musicUrl + 128k 解析为可用能力', () {
      final handshake = parser.parse(
        inited({'kw': declaration()}),
      );

      expect(handshake.platforms, {SourceCode.kw});
      expect(handshake.supports(SourceCode.kw, 'musicUrl'), isTrue);
      expect(handshake.qualitiesFor(SourceCode.kw), {'128k'});
      expect(handshake.diagnostics, isEmpty);
    });

    test('多平台握手分别保留各自能力', () {
      final handshake = parser.parse(
        inited({
          'kw': declaration(qualities: ['128k', '320k', 'flac']),
          'kg': declaration(qualities: ['128k']),
        }),
      );

      expect(handshake.platforms, {SourceCode.kw, kg});
      expect(handshake.qualitiesFor(SourceCode.kw), {'128k', '320k', 'flac'});
      expect(handshake.qualitiesFor(kg), {'128k'});
    });

    test('协议版本是 lx.version 2.0.0，不是 App 版本', () {
      expect(SourceHandshakeParser.protocolVersion, '2.0.0');
    });
  });

  group('schema 校验', () {
    test('载荷不是对象时 InitFailed', () {
      expect(
        () => parser.parse('kw'),
        throwsA(
          predicate<Object?>(
            (e) => initFailedCode(e) == ErrorCodes.sourceInitFailed,
          ),
        ),
      );
      expect(() => parser.parse(null), throwsA(isA<SourceException>()));
      expect(() => parser.parse([]), throwsA(isA<SourceException>()));
    });

    test('缺失 sources 或 sources 不是对象时 InitFailed', () {
      expect(() => parser.parse({}), throwsA(isA<SourceException>()));
      expect(
        () => parser.parse({'sources': 'kw'}),
        throwsA(isA<SourceException>()),
      );
      expect(
        () => parser.parse({'sources': []}),
        throwsA(isA<SourceException>()),
      );
    });

    test('sources 为空时 InitFailed', () {
      expect(
        () => parser.parse(inited({})),
        throwsA(
          predicate<Object?>(
            (e) => initFailedCode(e) == ErrorCodes.sourceInitFailed,
          ),
        ),
      );
    });

    test('外部拼写必须是 qualitys，写成 qualities 视为缺失', () {
      final handshake = parser.parse(
        inited({
          'kw': {'type': 'music', 'actions': ['musicUrl'], 'qualities': ['128k']},
          'kg': declaration(),
        }),
      );

      expect(handshake.platforms, {kg});
      expect(
        handshake.diagnostics.any(
          (entry) => entry.contains('platform:kw') && entry.contains('quality'),
        ),
        isTrue,
      );
    });

    test('能力声明不是对象时被过滤', () {
      final handshake = parser.parse(inited({'kw': 'musicUrl', 'kg': declaration()}));

      expect(handshake.platforms, {kg});
      expect(
        handshake.diagnostics,
        contains('platform:kw:能力声明不是对象'),
      );
    });
  });

  group('过滤未知平台、action 与音质', () {
    test('未知平台被过滤并记录诊断', () {
      final handshake = parser.parse(
        inited({'xx': declaration(), 'kw': declaration()}),
      );

      expect(handshake.platforms, {SourceCode.kw});
      expect(
        handshake.diagnostics,
        contains('platform:xx:未知或不支持的平台'),
      );
    });

    test('local 不在 P1 在线平台表内', () {
      final handshake = parser.parse(
        inited({'local': declaration(), 'kw': declaration()}),
      );

      expect(handshake.platforms, {SourceCode.kw});
    });

    test('只有未知平台时激活失败', () {
      expect(
        () => parser.parse(inited({'xx': declaration()})),
        throwsA(
          predicate<Object?>(
            (e) => initFailedCode(e) == ErrorCodes.sourceInitFailed,
          ),
        ),
      );
    });

    test('在线平台只接受 musicUrl，lyric/pic 不作为能力', () {
      final handshake = parser.parse(
        inited({
          'kw': declaration(actions: ['musicUrl', 'lyric', 'pic']),
        }),
      );

      expect(handshake.capabilities[SourceCode.kw]!.actions, {'musicUrl'});
      expect(
        handshake.diagnostics.where((entry) => entry.contains('action')).length,
        2,
      );
    });

    test('只有 lyric/pic 的平台没有可用 action，被整体过滤', () {
      expect(
        () => parser.parse(inited({'kw': declaration(actions: ['lyric', 'pic'])})),
        throwsA(isA<SourceException>()),
      );
    });

    test('actions 缺失或不是数组时被过滤', () {
      final handshake = parser.parse(
        inited({
          'kw': {'qualitys': ['128k']},
          'kg': declaration(),
        }),
      );

      expect(handshake.platforms, {kg});
    });

    test('未知音质被过滤，保留平台原始枚举', () {
      final handshake = parser.parse(
        inited({
          'kw': declaration(qualities: ['128k', '999k', 'flac24bit', '']),
        }),
      );

      expect(handshake.qualitiesFor(SourceCode.kw), {'128k', 'flac24bit'});
      expect(
        handshake.diagnostics,
        contains('platform:kw:quality:999k:未知取值'),
      );
    });

    test('音质交集为空的平台被整体过滤，激活失败', () {
      expect(
        () => parser.parse(inited({'kw': declaration(qualities: ['999k'])})),
        throwsA(
          predicate<Object?>(
            (e) => initFailedCode(e) == ErrorCodes.sourceInitFailed,
          ),
        ),
      );
    });

    test('大小写不同的同一平台只保留首个声明', () {
      final handshake = parser.parse(
        inited({'kw': declaration(), 'KW': declaration(qualities: ['flac'])}),
      );

      expect(handshake.qualitiesFor(SourceCode.kw), {'128k'});
      expect(
        handshake.diagnostics,
        contains('platform:KW:重复声明，保留首个'),
      );
    });

    test('非字符串平台名被过滤', () {
      final handshake = parser.parse({
        'sources': <Object?, Object?>{1: declaration(), 'kw': declaration()},
      });

      expect(handshake.platforms, {SourceCode.kw});
      expect(
        handshake.diagnostics.any((entry) => entry.startsWith('platform:')),
        isTrue,
      );
    });
  });

  group('音质交集', () {
    test('目录质量提示必须与脚本声明求交集', () {
      final handshake = parser.parse(
        inited({'kw': declaration(qualities: ['128k', 'flac'])}),
      );

      expect(
        handshake.intersectQualities(SourceCode.kw, ['128k', '320k', 'flac']),
        {'128k', 'flac'},
      );
    });

    test('交集为空表示该曲目无法按声明音质解析', () {
      final handshake = parser.parse(
        inited({'kw': declaration(qualities: ['flac24bit'])}),
      );

      expect(
        handshake.intersectQualities(SourceCode.kw, ['128k', '320k']),
        isEmpty,
      );
    });

    test('未声明的平台没有音质', () {
      final handshake = parser.parse(inited({'kw': declaration()}));

      expect(handshake.qualitiesFor(kg), isEmpty);
      expect(handshake.supports(kg, 'musicUrl'), isFalse);
    });
  });
}
