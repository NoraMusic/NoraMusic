import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';

void main() {
  final scriptId = SourceScriptId('123e4567-e89b-12d3-a456-426614174000');
  final candidateId = SourceScriptId('223e4567-e89b-12d3-a456-426614174000');
  const hash = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
  const otherHash = 'b1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
  final readyAt = DateTime.utc(2026, 9, 25, 12);

  final kwMusicUrl = SourceCapability(
    actions: const {'musicUrl'},
    qualities: const {'128k'},
  );

  const initFailed = AppError(
    code: ErrorCodes.sourceInitFailed,
    message: '握手失败',
    kind: AppErrorKind.validation,
    retryable: false,
  );

  ActiveSourceState activating() => const ActiveSourceState.idle().beginActivation(
    scriptId: scriptId,
    scriptSha256: hash,
  );

  ActiveSourceState ready() => activating().handshakeSucceeded(
    capabilities: {SourceCode.kw: kwMusicUrl},
    at: readyAt,
  );

  group('初始状态', () {
    test('无激活脚本时不暴露任何能力', () {
      const idle = ActiveSourceState.idle();

      expect(idle.phase, ActiveSourcePhase.idle);
      expect(idle.runtimeGeneration, 0);
      expect(idle.capabilities, isEmpty);
      expect(idle.isReady, isFalse);
      expect(idle.scriptId, isNull);
      expect(idle.supports(SourceCode.kw, 'musicUrl'), isFalse);
      expect(idle.noActiveSourceError().code, ErrorCodes.noActiveSource);
    });
  });

  group('激活握手', () {
    test('激活递增代次并进入 initializing', () {
      final state = activating();

      expect(state.phase, ActiveSourcePhase.initializing);
      expect(state.runtimeGeneration, 1);
      expect(state.isTransitioning, isTrue);
      expect(state.capabilities, isEmpty);
    });

    test('握手成功后才对外声明能力', () {
      final state = ready();

      expect(state.phase, ActiveSourcePhase.ready);
      expect(state.isReady, isTrue);
      expect(state.platforms, {SourceCode.kw});
      expect(state.supports(SourceCode.kw, 'musicUrl'), isTrue);
      expect(state.supports(SourceCode.kw, 'lyric'), isFalse);
      expect(state.supportsQuality(SourceCode.kw, '128k'), isTrue);
      expect(state.supportsQuality(SourceCode.kw, 'flac'), isFalse);
      expect(state.readyAt, readyAt);
      expect(state.runtimeGeneration, 1);
    });

    test('握手成功必须带能力，空能力不是 ready', () {
      expect(
        () => activating().handshakeSucceeded(capabilities: const {}, at: readyAt),
        throwsStateError,
      );
    });

    test('readyAt 必须是 UTC', () {
      expect(
        () => activating().handshakeSucceeded(
          capabilities: {SourceCode.kw: kwMusicUrl},
          at: DateTime(2026, 9, 25, 12),
        ),
        throwsFormatException,
      );
    });

    test('非切换中不能接受握手结果', () {
      expect(
        () => const ActiveSourceState.idle().handshakeSucceeded(
          capabilities: {SourceCode.kw: kwMusicUrl},
          at: readyAt,
        ),
        throwsStateError,
      );
      expect(
        () => ready().handshakeSucceeded(
          capabilities: {SourceCode.kw: kwMusicUrl},
          at: readyAt,
        ),
        throwsStateError,
      );
    });

    test('激活已在进行中时不能重复激活', () {
      expect(
        () => activating().beginActivation(
          scriptId: candidateId,
          scriptSha256: otherHash,
        ),
        throwsStateError,
      );
    });

    test('握手失败保留脚本引用与错误，不丢弃导入记录', () {
      final state = activating().handshakeFailed(error: initFailed);

      expect(state.phase, ActiveSourcePhase.failed);
      expect(state.error?.code, ErrorCodes.sourceInitFailed);
      expect(state.scriptId, scriptId);
      expect(state.scriptSha256, hash);
      expect(state.capabilities, isEmpty);
    });
  });

  group('切源', () {
    test('切换中不暴露旧进程能力', () {
      final switching = ready().beginSwitch(
        scriptId: candidateId,
        scriptSha256: otherHash,
      );

      expect(switching.phase, ActiveSourcePhase.switching);
      expect(switching.isTransitioning, isTrue);
      expect(switching.capabilities, isEmpty);
      expect(switching.supports(SourceCode.kw, 'musicUrl'), isFalse);
      expect(switching.runtimeGeneration, 2);
      expect(switching.scriptId, candidateId);
    });

    test('候选握手成功后才提交为新激活源', () {
      final state = ready()
          .beginSwitch(scriptId: candidateId, scriptSha256: otherHash)
          .handshakeSucceeded(
            capabilities: {SourceCode.kw: kwMusicUrl},
            at: readyAt,
          );

      expect(state.isReady, isTrue);
      expect(state.scriptId, candidateId);
      expect(state.scriptSha256, otherHash);
    });

    test('只有就绪状态能切源', () {
      expect(
        () => const ActiveSourceState.idle().beginSwitch(
          scriptId: candidateId,
          scriptSha256: otherHash,
        ),
        throwsStateError,
      );
      expect(
        () => activating().beginSwitch(
          scriptId: candidateId,
          scriptSha256: otherHash,
        ),
        throwsStateError,
      );
    });

    test('候选失败后恢复原源需要重新握手', () {
      final failed = ready()
          .beginSwitch(scriptId: candidateId, scriptSha256: otherHash)
          .handshakeFailed(error: initFailed);

      expect(failed.phase, ActiveSourcePhase.failed);
      expect(failed.capabilities, isEmpty);

      final restored = failed
          .beginActivation(scriptId: scriptId, scriptSha256: hash)
          .handshakeSucceeded(
            capabilities: {SourceCode.kw: kwMusicUrl},
            at: readyAt,
          );

      expect(restored.scriptId, scriptId);
      expect(restored.isReady, isTrue);
      expect(restored.runtimeGeneration, 3);
    });
  });

  group('崩溃与恢复', () {
    test('进程死亡标 SourceCrashed、清能力并递增代次', () {
      final crashed = ready().runtimeCrashed(reason: 'binder death');

      expect(crashed.phase, ActiveSourcePhase.failed);
      expect(crashed.error?.code, ErrorCodes.sourceCrashed);
      expect(crashed.error?.retryable, isTrue);
      expect(crashed.capabilities, isEmpty);
      expect(crashed.runtimeGeneration, 2);
    });

    test('无运行时时不存在崩溃', () {
      expect(
        () => const ActiveSourceState.idle().runtimeCrashed(reason: 'x'),
        throwsStateError,
      );
    });

    test('崩溃后旧代次结果不能复活旧源', () {
      final crashed = ready().runtimeCrashed(reason: 'binder death');

      expect(
        crashed.acceptsResultFrom(
          resultScriptId: scriptId,
          resultScriptSha256: hash,
          resultGeneration: 1,
        ),
        isFalse,
      );
    });

    test('最多一次自动恢复，第二次崩溃后必须等用户重试', () {
      final firstCrash = ready().runtimeCrashed(reason: 'deadlock');
      final recovered = firstCrash.attemptAutomaticRecovery();

      expect(recovered, isNotNull);
      expect(recovered!.phase, ActiveSourcePhase.initializing);
      expect(recovered.automaticRecoveryAttempts, 1);
      expect(recovered.runtimeGeneration, 3);

      final secondCrash = recovered.runtimeCrashed(reason: 'deadlock again');

      expect(secondCrash.attemptAutomaticRecovery(), isNull);
      expect(secondCrash.phase, ActiveSourcePhase.failed);
    });

    test('用户显式重试重新开始自动恢复额度', () {
      final state = ready()
          .runtimeCrashed(reason: 'deadlock')
          .attemptAutomaticRecovery()!
          .runtimeCrashed(reason: 'deadlock again');

      expect(state.attemptAutomaticRecovery(), isNull);

      final retried = state.userRetry();

      expect(retried.phase, ActiveSourcePhase.initializing);
      expect(retried.automaticRecoveryAttempts, 0);
      expect(retried.error, isNull);
      expect(retried.runtimeGeneration, state.runtimeGeneration + 1);
    });

    test('只有失败状态能被用户重试', () {
      expect(() => ready().userRetry(), throwsStateError);
      expect(() => const ActiveSourceState.idle().userRetry(), throwsStateError);
    });

    test('非失败状态不存在自动恢复', () {
      expect(ready().attemptAutomaticRecovery(), isNull);
      expect(const ActiveSourceState.idle().attemptAutomaticRecovery(), isNull);
    });
  });

  group('停用与重启', () {
    test('停用撤销代次并清空能力', () {
      final deactivated = ready().deactivate();

      expect(deactivated.phase, ActiveSourcePhase.idle);
      expect(deactivated.capabilities, isEmpty);
      expect(deactivated.scriptId, isNull);
      expect(deactivated.runtimeGeneration, 2);
    });

    test('停用后旧请求全部失效', () {
      final deactivated = ready().deactivate();

      expect(
        deactivated.acceptsResultFrom(
          resultScriptId: scriptId,
          resultScriptSha256: hash,
          resultGeneration: 1,
        ),
        isFalse,
      );
    });

    test('已经空闲时停用是恒等操作', () {
      const idle = ActiveSourceState.idle();
      expect(identical(idle.deactivate(), idle), isTrue);
    });

    test('进程重启后不把数据库 READY 当当前能力', () {
      final restored = ready().demotedForProcessRestart();

      expect(restored.phase, ActiveSourcePhase.failed);
      expect(restored.capabilities, isEmpty);
      expect(restored.isReady, isFalse);
      expect(restored.error?.code, ErrorCodes.sourceInitFailed);
      expect(restored.error?.retryable, isTrue);
      expect(restored.runtimeGeneration, 2);
      expect(restored.scriptId, scriptId);
    });

    test('空闲状态重启后仍然空闲', () {
      const idle = ActiveSourceState.idle();
      expect(identical(idle.demotedForProcessRestart(), idle), isTrue);
    });
  });

  group('结果归属', () {
    test('只有脚本、哈希与代次同时匹配才接受结果', () {
      final state = ready();

      expect(
        state.acceptsResultFrom(
          resultScriptId: scriptId,
          resultScriptSha256: hash,
          resultGeneration: 1,
        ),
        isTrue,
      );
      expect(
        state.acceptsResultFrom(
          resultScriptId: candidateId,
          resultScriptSha256: hash,
          resultGeneration: 1,
        ),
        isFalse,
      );
      expect(
        state.acceptsResultFrom(
          resultScriptId: scriptId,
          resultScriptSha256: otherHash,
          resultGeneration: 1,
        ),
        isFalse,
      );
      expect(
        state.acceptsResultFrom(
          resultScriptId: scriptId,
          resultScriptSha256: hash,
          resultGeneration: 2,
        ),
        isFalse,
      );
    });
  });
}
