import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/gen/lx_runtime_api.dart';
import 'package:noramusic/infrastructure/lx/pigeon_lx_runtime_gateway.dart';

void main() {
  testWidgets('cold bind plus handshake can exceed ten seconds', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = BasicMessageChannel<Object?>(
      'dev.flutter.pigeon.noramusic.LxRuntimeHostApi.loadScript',
      LxRuntimeHostApi.pigeonChannelCodec,
    );
    final reply = Completer<Object?>();
    messenger.setMockDecodedMessageHandler(channel, (_) => reply.future);
    final gateway = PigeonLxRuntimeGateway(binaryMessenger: messenger);
    Object? failure;
    Map<String, Object?>? result;
    final pending = gateway
        .loadScript(
          LoadScriptCommand(
            scriptId: SourceScriptId('00000000-0000-4000-8000-000000000001'),
            scriptSha256: '1'.padLeft(64, '0'),
            scriptFileReference: 'sources/test.js',
            runtimeGeneration: 1,
          ),
        )
        .then(
          (value) {
            result = value;
          },
          onError: (Object e) {
            failure = e;
          },
        );
    await tester.pump(const Duration(seconds: 12));
    expect(failure, isNull);
    expect(result, isNull);
    reply.complete([
      LxLoadResult(runtimeGeneration: 1, sourcesJson: '{"sources":{}}'),
    ]);
    await tester.pump();
    await pending;
    expect(result, {'sources': <String, Object?>{}});
    messenger.setMockDecodedMessageHandler(channel, null);
    await gateway.dispose();
  });
}
