import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/gen/lx_runtime_api.dart';
import 'package:noramusic/infrastructure/lx/pigeon_lx_runtime_gateway.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = BasicMessageChannel<Object?>(
    'dev.flutter.pigeon.noramusic.LxRuntimeHostApi.requestMusicUrl',
    LxRuntimeHostApi.pigeonChannelCodec,
  );
  late PigeonLxRuntimeGateway gateway;
  late LxMusicUrlResult reply;
  final command = RequestMusicUrlCommand(
    runtimeGeneration: 3,
    requestId: 'host-1',
    platform: SourceCode.kw,
    quality: '128k',
    musicInfo: const {'songId': '1'},
    remainingBudgetMs: 8000,
  );

  setUp(() {
    gateway = PigeonLxRuntimeGateway(binaryMessenger: messenger);
    reply = LxMusicUrlResult(
      requestId: command.requestId,
      runtimeGeneration: command.runtimeGeneration,
      envelopeJson:
          '{"source":"kw","action":"musicUrl","runtimeGeneration":99,'
          '"data":{"url":"https://cdn.example.invalid/test.mp3"}}',
    );
    messenger.setMockDecodedMessageHandler(channel, (_) async => [reply]);
  });

  tearDown(() async {
    messenger.setMockDecodedMessageHandler(channel, null);
    await gateway.dispose();
  });

  test('native console event retains script identity and generation', () async {
    const id = '00000000-0000-4000-8000-000000000001';
    final next = gateway.events.first;
    gateway.runtimeEvent(
      LxRuntimeEventDto(
        scriptId: id,
        runtimeGeneration: 3,
        eventType: 'log',
        payloadJson: 'warn: controlled warning',
      ),
    );
    final event = await next as RuntimeLogEvent;
    expect(event.scriptId.value, id);
    expect(event.runtimeGeneration, 3);
    expect(event.message, 'warn: controlled warning');
  });

  test(
    'native StaleGeneration maps to a structured recoverable error',
    () async {
      reply.error = LxErrorInfo(
        code: 'StaleGeneration',
        message: 'arbitrary native wording',
        retryable: false,
      );
      await expectLater(
        gateway.requestMusicUrl(command),
        throwsA(
          isA<SourceException>()
              .having(
                (e) => e.error.code,
                'code',
                ErrorCodes.sourceRuntimeUnavailable,
              )
              .having((e) => e.error.retryable, 'retryable', isTrue),
        ),
      );
    },
  );

  test('generation is assigned by the host, not script JSON', () async {
    final result = await gateway.requestMusicUrl(command);
    expect(result.runtimeGeneration, 3);
  });

  for (final mismatch in ['requestId', 'generation']) {
    test(
      'mismatched $mismatch cannot be stamped as a current result',
      () async {
        if (mismatch == 'requestId') {
          reply.requestId = 'other';
        } else {
          reply.runtimeGeneration = 1;
        }
        await expectLater(
          gateway.requestMusicUrl(command),
          throwsA(
            isA<SourceException>()
                .having((e) => e.error.code, 'code', ErrorCodes.sourceCrashed)
                .having((e) => e.error.kind, 'kind', AppErrorKind.conflict),
          ),
        );
      },
    );
  }
}
