import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';

void main() {
  final scriptId = SourceScriptId('123e4567-e89b-12d3-a456-426614174000');
  const hash = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

  ResolvedUrlEnvelope envelope(String url) => ResolvedUrlEnvelope(
    source: SourceCode.kw,
    action: RuntimeProtocol.actionMusicUrl,
    quality: '128k',
    url: url,
  );

  group('解析结果信封', () {
    test('只接受 HTTP(S) URL', () {
      expect(
        envelope('https://audio.example.invalid/a.mp3').url,
        'https://audio.example.invalid/a.mp3',
      );
      expect(
        envelope('http://audio.example.invalid/a.mp3').url,
        'http://audio.example.invalid/a.mp3',
      );
    });

    test('file/content/javascript/data 一律拒绝', () {
      for (final url in [
        'file:///sdcard/Music/a.mp3',
        'content://media/external/audio/media/1',
        'javascript:alert(1)',
        'data:audio/mpeg;base64,AAAA',
        'rtsp://audio.example.invalid/a',
        'not a url',
      ]) {
        expect(
          () => envelope(url),
          throwsFormatException,
          reason: url,
        );
      }
    });

    test('URL 不能携带凭据', () {
      expect(
        () => envelope('https://user:pass@audio.example.invalid/a.mp3'),
        throwsFormatException,
      );
      expect(
        () => envelope('https://audio.example.invalid/a.mp3?token=abc'),
        throwsFormatException,
      );
      expect(
        () => envelope('https://audio.example.invalid/a.mp3?Cookie=x'),
        throwsFormatException,
      );
    });

    test('长度上限 2048：恰好等于允许，超出拒绝', () {
      const prefix = 'https://example.invalid/';
      final atLimit = prefix + 'a' * (2048 - prefix.length);
      final overLimit = prefix + 'a' * (2049 - prefix.length);

      expect(atLimit, hasLength(2048));
      expect(() => envelope(atLimit), returnsNormally);
      expect(
        () => envelope(overLimit),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('length limit'),
          ),
        ),
      );
      expect(RuntimeBridgeSchema.maxUrlLength, 2048);
    });

    test('信封保留来源、action 与请求音质，供宿主二次校验', () {
      final result = envelope('https://audio.example.invalid/a.mp3');

      expect(result.source, SourceCode.kw);
      expect(result.action, 'musicUrl');
      expect(result.quality, '128k');
    });
  });

  group('命令 DTO', () {
    test('桥 schema 版本固定为 1', () {
      expect(RuntimeBridgeSchema.schemaVersion, 1);
    });

    test('loadScript 只传受控文件引用，不传脚本内容', () {
      final command = LoadScriptCommand(
        runtimeGeneration: 3,
        scriptId: scriptId,
        scriptSha256: hash,
        scriptFileReference: 'fd:42',
      );

      expect(command.runtimeGeneration, 3);
      expect(command.scriptId, scriptId);
      expect(command.scriptSha256, hash);
      expect(command.scriptFileReference, 'fd:42');
      expect(command.protocolVersion, RuntimeProtocol.protocolVersion);
      expect(command, isA<RuntimeCommand>());
    });

    test('requestMusicUrl 必填 requestId、音质与非负剩余预算', () {
      expect(
        () => RequestMusicUrlCommand(
          runtimeGeneration: 1,
          requestId: '  ',
          platform: SourceCode.kw,
          quality: '128k',
          musicInfo: const {'songmid': '100001'},
          remainingBudgetMs: 20000,
        ),
        throwsFormatException,
      );
      expect(
        () => RequestMusicUrlCommand(
          runtimeGeneration: 1,
          requestId: 'r1',
          platform: SourceCode.kw,
          quality: '',
          musicInfo: const {'songmid': '100001'},
          remainingBudgetMs: 20000,
        ),
        throwsFormatException,
      );
      expect(
        () => RequestMusicUrlCommand(
          runtimeGeneration: 1,
          requestId: 'r1',
          platform: SourceCode.kw,
          quality: '128k',
          musicInfo: const {'songmid': '100001'},
          remainingBudgetMs: -1,
        ),
        throwsFormatException,
      );
    });

    test('musicInfo 不可变，桥 DTO 不接受调用方后续修改', () {
      final musicInfo = <String, Object?>{'songmid': '100001'};
      final command = RequestMusicUrlCommand(
        runtimeGeneration: 1,
        requestId: 'r1',
        platform: SourceCode.kw,
        quality: '128k',
        musicInfo: musicInfo,
        remainingBudgetMs: 20000,
      );

      musicInfo['songmid'] = 'tampered';

      expect(command.musicInfo['songmid'], '100001');
      expect(
        () => command.musicInfo['extra'] = 1,
        throwsUnsupportedError,
      );
    });

    test('cancelRequest 与 disposeRuntime 都携带代次', () {
      const cancel = CancelRequestCommand(runtimeGeneration: 2, requestId: 'r1');
      const dispose = DisposeRuntimeCommand(
        runtimeGeneration: 2,
        reason: DisposeReason.sourceSwitched,
      );

      expect(cancel.runtimeGeneration, 2);
      expect(dispose.runtimeGeneration, 2);
      expect(dispose.reason, DisposeReason.sourceSwitched);
    });
  });

  group('事件 DTO', () {
    test('事件携带脚本身份与代次，供宿主拒绝旧结果', () {
      final event = RuntimeResultEvent(
        scriptId: scriptId,
        runtimeGeneration: 1,
        requestId: 'r1',
        envelope: envelope('https://audio.example.invalid/a.mp3'),
      );

      expect(event.scriptId, scriptId);
      expect(event.runtimeGeneration, 1);
      expect(event.requestId, 'r1');
      expect(event, isA<RuntimeEvent>());
    });

    test('崩溃事件不带 requestId，按代次统一拒绝 pending', () {
      final crash = RuntimeCrashEvent(
        scriptId: scriptId,
        runtimeGeneration: 1,
        reason: 'binder death',
      );

      expect(crash.requestId, isNull);
      expect(crash.reason, 'binder death');
    });

    test('inited 事件携带 sources 载荷，由握手解析器校验', () {
      final event = RuntimeInitializedEvent(
        scriptId: scriptId,
        runtimeGeneration: 1,
        sources: const {},
      );
      expect(event.sources, isEmpty);
    });

    test('LX 对外协议常量与 preload 快照一致', () {
      expect(RuntimeProtocol.protocolVersion, '2.0.0');
      expect(RuntimeProtocol.env, 'mobile');
      expect(RuntimeProtocol.eventRequest, 'request');
      expect(RuntimeProtocol.eventInited, 'inited');
      expect(RuntimeProtocol.eventUpdateAlert, 'updateAlert');
      expect(RuntimeProtocol.actionMusicUrl, 'musicUrl');
    });
  });
}
