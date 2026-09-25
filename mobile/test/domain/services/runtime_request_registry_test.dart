import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/runtime_request_registry.dart';

void main() {
  final scriptId = SourceScriptId('123e4567-e89b-12d3-a456-426614174000');
  final otherScriptId = SourceScriptId('223e4567-e89b-12d3-a456-426614174000');
  const hash = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

  RuntimeRequestToken token(
    String requestId,
    RuntimeRequestChannel channel, {
    SourceScriptId? id,
    String sha256 = hash,
    int generation = 1,
  }) => RuntimeRequestToken(
    requestId: requestId,
    channel: channel,
    scriptId: id ?? scriptId,
    scriptSha256: sha256,
    runtimeGeneration: generation,
  );

  group('在途请求登记与结算', () {
    test('四项全部匹配才结算，结算后登记被移除', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));

      final settlement = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(settlement.outcome, RuntimeSettlementOutcome.accepted);
      expect(settlement.isAccepted, isTrue);
      expect(settlement.token?.requestId, 'r1');
      expect(registry.isEmpty, isTrue);
    });

    test('同一个 requestId 重复结算，第二次按晚到结果丢弃', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));

      registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );
      final second = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(second.outcome, RuntimeSettlementOutcome.unknownRequest);
      expect(second.mustDiscard, isTrue);
    });

    test('HTTP 回调不能完成播放请求：两张表严格分开', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));

      final crossChannel = registry.settle(
        channel: RuntimeRequestChannel.http,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(crossChannel.outcome, RuntimeSettlementOutcome.wrongChannel);
      expect(crossChannel.mustDiscard, isTrue);
      expect(registry.pendingHostCount, 1);
      expect(registry.pendingHttpCount, 0);
    });

    test('同 requestId 在两张表并存时各自独立结算', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));
      registry.register(token('r1', RuntimeRequestChannel.http));

      final httpSettlement = registry.settle(
        channel: RuntimeRequestChannel.http,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(httpSettlement.isAccepted, isTrue);
      expect(registry.pendingHttpCount, 0);
      expect(registry.pendingHostCount, 1);
      expect(
        registry.isPending('r1', RuntimeRequestChannel.host),
        isTrue,
      );
    });

    test('取消后到达的结果按未知请求丢弃', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));

      expect(
        registry.cancel('r1', RuntimeRequestChannel.host)?.requestId,
        'r1',
      );

      final late = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(late.outcome, RuntimeSettlementOutcome.unknownRequest);
      expect(registry.cancel('r1', RuntimeRequestChannel.host), isNull);
    });

    test('旧代次结果被判为 stale，且保留登记供诊断', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host, generation: 2));

      final stale = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );

      expect(stale.outcome, RuntimeSettlementOutcome.staleGeneration);
      expect(stale.mustDiscard, isTrue);
      expect(registry.pendingHostCount, 1);
    });

    test('脚本身份或哈希不符时拒绝结算', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('r1', RuntimeRequestChannel.host));

      final wrongScript = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: otherScriptId,
        scriptSha256: hash,
        runtimeGeneration: 1,
      );
      final wrongHash = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: 'r1',
        scriptId: scriptId,
        scriptSha256: 'b' * 64,
        runtimeGeneration: 1,
      );

      expect(wrongScript.outcome, RuntimeSettlementOutcome.mismatchedScript);
      expect(wrongHash.outcome, RuntimeSettlementOutcome.mismatchedScript);
      expect(registry.pendingHostCount, 1);
    });

    test('代次失效只拒绝该代次的 pending，跨两张表', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('h1', RuntimeRequestChannel.host, generation: 1));
      registry.register(token('h2', RuntimeRequestChannel.host, generation: 2));
      registry.register(token('p1', RuntimeRequestChannel.http, generation: 1));
      registry.register(token('p2', RuntimeRequestChannel.http, generation: 2));

      final rejected = registry.invalidateGeneration(1);

      expect(rejected.map((entry) => entry.requestId).toSet(), {'h1', 'p1'});
      expect(registry.pendingHostCount, 1);
      expect(registry.pendingHttpCount, 1);
    });

    test('进程回收清空全部在途请求', () {
      final registry = RuntimeRequestRegistry();
      registry.register(token('h1', RuntimeRequestChannel.host));
      registry.register(token('p1', RuntimeRequestChannel.http));

      final rejected = registry.invalidateAll();

      expect(rejected, hasLength(2));
      expect(registry.isEmpty, isTrue);
    });

    test('从未发出的 requestId 是未知请求，不是错误', () {
      final registry = RuntimeRequestRegistry();

      expect(
        registry
            .settle(
              channel: RuntimeRequestChannel.host,
              requestId: 'ghost',
              scriptId: scriptId,
              scriptSha256: hash,
              runtimeGeneration: 1,
            )
            .outcome,
        RuntimeSettlementOutcome.unknownRequest,
      );
    });
  });

  group('运行预算', () {
    test('握手 10 秒、musicUrl 宿主 20 秒', () {
      expect(RuntimeBudget.handshake, const Duration(seconds: 10));
      expect(RuntimeBudget.musicUrlHost, const Duration(seconds: 20));
    });

    test('剩余预算随单调时钟递减，不为负', () {
      final clock = ManualMonotonicClock();
      final deadline = RuntimeBudget.startMusicUrl(clock);

      expect(deadline.remainingBudgetMs, 20000);

      clock.advance(const Duration(seconds: 5));
      expect(deadline.remainingBudgetMs, 15000);
      expect(deadline.elapsed, const Duration(seconds: 5));
      expect(deadline.isExpired, isFalse);

      clock.advance(const Duration(seconds: 30));
      expect(deadline.remaining, Duration.zero);
      expect(deadline.remainingBudgetMs, 0);
      expect(deadline.isExpired, isTrue);
    });

    test('单调时钟不能倒退', () {
      final clock = ManualMonotonicClock();
      expect(
        () => clock.advance(const Duration(seconds: -1)),
        throwsFormatException,
      );
    });

    test('脚本未声明子 HTTP 超时时用默认 13 秒', () {
      expect(
        RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: null,
          remainingHostBudget: const Duration(seconds: 20),
        ),
        RuntimeBudget.subHttpDefault,
      );
    });

    test('脚本声明值先裁到 60 秒上限', () {
      expect(
        RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: const Duration(seconds: 90),
          remainingHostBudget: const Duration(seconds: 120),
        ),
        RuntimeBudget.subHttpScriptMax,
      );
    });

    test('脚本声明值再裁到宿主剩余预算', () {
      expect(
        RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: const Duration(seconds: 30),
          remainingHostBudget: const Duration(seconds: 5),
        ),
        const Duration(seconds: 5),
      );
    });

    test('宿主预算耗尽时子 HTTP 预算为 0，不是负数', () {
      expect(
        RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: const Duration(seconds: 13),
          remainingHostBudget: Duration.zero,
        ),
        Duration.zero,
      );
    });

    test('负预算与负声明值被拒绝', () {
      expect(
        () => RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: const Duration(seconds: 5),
          remainingHostBudget: const Duration(seconds: -1),
        ),
        throwsFormatException,
      );
      expect(
        () => RuntimeBudget.resolveSubHttpTimeout(
          scriptRequested: const Duration(seconds: -5),
          remainingHostBudget: const Duration(seconds: 20),
        ),
        throwsFormatException,
      );
      expect(
        () => RuntimeDeadline(
          clock: ManualMonotonicClock(),
          budget: const Duration(seconds: -1),
        ),
        throwsFormatException,
      );
    });

    test('限额是固定值，不随脚本声明改变', () {
      expect(RuntimeLimits.jsHeapBytes, 64 * 1024 * 1024);
      expect(RuntimeLimits.jsStackBytes, 1024 * 1024);
      expect(RuntimeLimits.maxInFlightHttp, 4);
      expect(RuntimeLimits.maxResponseBodyBytes, 8 * 1024 * 1024);
      expect(RuntimeLimits.maxActiveTimers, 64);
      expect(RuntimeLimits.maxHostResolutions, 2);
      expect(RuntimeLimits.maxEventFrameBytes, 256 * 1024);
      expect(RuntimeLimits.maxScriptBytes, 9000000);
    });
  });

  group('并发闸门', () {
    test('HTTP 在途上限 4，同 requestId 重复获取幂等', () {
      final gate = RuntimeConcurrencyGate();

      for (var index = 0; index < 4; index++) {
        expect(gate.tryAcquireHttp('h$index'), isTrue);
      }
      expect(gate.tryAcquireHttp('h4'), isFalse);
      expect(gate.inFlightHttp, 4);

      expect(gate.tryAcquireHttp('h0'), isTrue);
      expect(gate.inFlightHttp, 4);

      gate.releaseHttp('h0');
      expect(gate.inFlightHttp, 3);
      expect(gate.tryAcquireHttp('h4'), isTrue);
    });

    test('宿主解析上限 2，当前项优先于预加载由调用方决定', () {
      final gate = RuntimeConcurrencyGate();

      expect(gate.tryAcquireResolution('current'), isTrue);
      expect(gate.tryAcquireResolution('preload'), isTrue);
      expect(gate.tryAcquireResolution('another'), isFalse);
      expect(gate.activeResolutions, 2);

      gate.releaseResolution('current');
      expect(gate.tryAcquireResolution('another'), isTrue);
    });

    test('HTTP 与宿主解析分表计数，互不占用', () {
      final gate = RuntimeConcurrencyGate();

      expect(gate.tryAcquireHttp('r1'), isTrue);
      expect(gate.activeResolutions, 0);
      expect(gate.tryAcquireResolution('r1'), isTrue);
      expect(gate.inFlightHttp, 1);
    });

    test('timer 上限 64，释放不会低于 0', () {
      final gate = RuntimeConcurrencyGate();

      for (var index = 0; index < 64; index++) {
        expect(gate.tryAcquireTimer(), isTrue);
      }
      expect(gate.tryAcquireTimer(), isFalse);

      gate.releaseTimer();
      expect(gate.activeTimers, 63);
      gate.releaseTimer();
      gate.releaseTimer();
      expect(gate.activeTimers, 61);
    });

    test('代次失效时清空全部计数', () {
      final gate = RuntimeConcurrencyGate();
      gate.tryAcquireHttp('h1');
      gate.tryAcquireResolution('r1');
      gate.tryAcquireTimer();

      gate.reset();

      expect(gate.inFlightHttp, 0);
      expect(gate.activeResolutions, 0);
      expect(gate.activeTimers, 0);
    });

    test('非正限额是配置错误', () {
      expect(
        () => RuntimeConcurrencyGate(maxInFlightHttp: 0),
        throwsFormatException,
      );
      expect(
        () => RuntimeConcurrencyGate(maxHostResolutions: 0),
        throwsFormatException,
      );
      expect(
        () => RuntimeConcurrencyGate(maxActiveTimers: -1),
        throwsFormatException,
      );
    });
  });
}
