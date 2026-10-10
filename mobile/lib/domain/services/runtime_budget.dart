import 'dart:async';
import 'dart:math' as math;

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';

/// 单调时钟。
///
/// 运行预算必须用单调计时：`RequestScope` 的 `DateTime` deadline 只用于
/// 显示和日志，系统校时不能延长或缩短脚本的运行预算。
abstract interface class MonotonicClock {
  /// 返回单调流逝的时间，只增不减。
  Duration now();
}

/// 测试与受控验证用的可调单调时钟。
final class ManualMonotonicClock implements MonotonicClock {
  /// 以可选的初始流逝时间创建可调时钟。
  ManualMonotonicClock([this.elapsed = Duration.zero]);

  Duration elapsed;

  /// 返回当前设置的流逝时间。
  @override
  Duration now() => elapsed;

  /// 把时钟向前推进 [duration]；禁止倒退，保证单调语义。
  void advance(Duration duration) {
    if (duration.isNegative) {
      throw FormatException('A monotonic clock must not go backwards');
    }
    elapsed += duration;
  }
}

/// 生产用单调时钟，基于 [Stopwatch]，不受系统校时影响。
final class StopwatchMonotonicClock implements MonotonicClock {
  /// 创建并立即启动内部秒表。
  StopwatchMonotonicClock() : _stopwatch = Stopwatch()..start();

  final Stopwatch _stopwatch;

  /// 返回秒表累计流逝时间。
  @override
  Duration now() => _stopwatch.elapsed;
}

/// 一次运行时操作的单调截止点。
///
/// 跨进程桥只传 [remainingBudgetMs]，原生侧收到后建立自己的单调截止点，
/// 不回传绝对时间戳。
final class RuntimeDeadline {
  /// 以单调时钟与预算建立截止点；[startedAt] 缺省取当前时刻，预算为负直接拒绝。
  RuntimeDeadline({
    required MonotonicClock clock,
    required Duration budget,
    Duration? startedAt,
  }) : _clock = clock,
       _budget = budget,
       _startedAt = startedAt ?? clock.now() {
    if (budget.isNegative) {
      throw FormatException('Runtime budget must not be negative');
    }
  }

  final MonotonicClock _clock;
  final Duration _budget;
  final Duration _startedAt;

  /// 初始预算总额。
  Duration get budget => _budget;

  /// 已消耗时间；时钟读数异常回拨时钳到零。
  Duration get elapsed {
    final delta = _clock.now() - _startedAt;
    return delta.isNegative ? Duration.zero : delta;
  }

  /// 剩余预算，最小为 0，永不为负。
  Duration get remaining {
    final left = _budget - elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// 桥承载的剩余预算，最小为 0，永不为负。
  int get remainingBudgetMs => remaining.inMilliseconds;

  /// 预算是否已耗尽。
  bool get isExpired => remaining == Duration.zero;
}

/// 一次调用方的完整预算周期：横跨启动、恢复与两次解析尝试，
/// 期间取消信号与截止时间共享。
final class RuntimeCall {
  /// 以 musicUrl 宿主预算建立调用周期；未注入取消信号时自建一个。
  RuntimeCall({required MonotonicClock clock, CancellationSignal? cancellation})
    : deadline = RuntimeBudget.startMusicUrl(clock),
      cancellation = cancellation ?? CancellationSignal();

  final RuntimeDeadline deadline;
  final CancellationSignal cancellation;

  static const _cancelled = SourceException(
    AppError(
      code: 'Cancelled',
      message: '播放解析已取消',
      kind: AppErrorKind.conflict,
      retryable: false,
    ),
  );
  static const _expired = SourceException(
    AppError(
      code: ErrorCodes.sourceTimeout,
      message: '获取播放资源超时，请重试',
      kind: AppErrorKind.timeout,
      retryable: true,
    ),
  );

  /// 检查取消或超时，任一命中即抛出对应的 [SourceException]。
  void check() {
    if (cancellation.isCancelled) throw _cancelled;
    if (deadline.isExpired) throw _expired;
  }

  /// 在取消信号与剩余预算约束下等待 [work]；返回后再次校验，
  /// 防止预算耗尽后继续推进后续步骤。
  Future<T> wait<T>(Future<T> work) async {
    // 即便取消信号早于任务启动到达，取消处理器也已挂上。
    final pending = Future.any<T>([
      work,
      cancellation.whenCancelled.then<T>((_) => throw _cancelled),
    ]).timeout(deadline.remaining, onTimeout: () => throw _expired);
    final value = await pending;
    check();
    return value;
  }
}

/// 运行时预算固定值。
///
/// `Future.timeout` 只停止 Dart 侧等待，不能结束 JS 执行；超时后必须由
/// 独立 watchdog 回收运行进程，这一层只负责判定预算是否耗尽。
abstract final class RuntimeBudget {
  /// 激活握手预算。
  static const Duration handshake = Duration(seconds: 10);

  /// musicUrl 宿主 deadline。
  static const Duration musicUrlHost = Duration(seconds: 20);

  /// 脚本内子 HTTP 请求默认超时。
  static const Duration subHttpDefault = Duration(seconds: 13);

  /// 脚本可声明的子 HTTP 超时上限，仍会被裁到宿主剩余预算。
  static const Duration subHttpScriptMax = Duration(seconds: 60);

  /// 脚本未声明时取默认值；声明值先裁到 [subHttpScriptMax]，
  /// 再裁到宿主剩余预算，取三者最小值。
  static Duration resolveSubHttpTimeout({
    Duration? scriptRequested,
    required Duration remainingHostBudget,
  }) {
    if (remainingHostBudget.isNegative) {
      throw FormatException('Remaining host budget must not be negative');
    }
    final requested = scriptRequested ?? subHttpDefault;
    if (requested.isNegative) {
      throw FormatException('Script timeout must not be negative');
    }
    final cappedByScript = requested > subHttpScriptMax
        ? subHttpScriptMax
        : requested;
    final capped = cappedByScript > remainingHostBudget
        ? remainingHostBudget
        : cappedByScript;
    return capped.isNegative ? Duration.zero : capped;
  }

  /// 一次 musicUrl 请求可用的宿主预算。
  static RuntimeDeadline startMusicUrl(
    MonotonicClock clock, {
    Duration budget = musicUrlHost,
  }) => RuntimeDeadline(clock: clock, budget: budget);

  /// 一次激活握手可用的预算。
  static RuntimeDeadline startHandshake(
    MonotonicClock clock, {
    Duration budget = handshake,
  }) => RuntimeDeadline(clock: clock, budget: budget);
}

/// 运行时资源限额。绑定库不支持某项限制时必须验证替代方案并记录，
/// 不能写了配置就认为已生效。
abstract final class RuntimeLimits {
  /// JS 堆上限 64 MB。
  static const int jsHeapBytes = 64 * 1024 * 1024;
  /// JS 栈上限 1 MB。
  static const int jsStackBytes = 1 * 1024 * 1024;
  /// 子 HTTP 响应体上限 8 MB。
  static const int maxResponseBodyBytes = 8 * 1024 * 1024;
  /// 脚本活跃 timer 数量上限。
  static const int maxActiveTimers = 64;

  /// 事件帧上限；大脚本走只读文件描述符或分块传输，不塞进单次 Binder 消息。
  static const int maxEventFrameBytes = 256 * 1024;

  /// 脚本导入字节上限，与 `SourceScriptValidator.maxScriptBytes` 一致。
  static const int maxScriptBytes = 9000000;
}

/// HTTP 与宿主解析只登记所有权，不限制并发；脚本 timer 保留安全上限。
final class RuntimeConcurrencyGate {
  /// 创建并发门闸；timer 上限必须为正。
  RuntimeConcurrencyGate({
    this.maxActiveTimers = RuntimeLimits.maxActiveTimers,
  }) {
    if (maxActiveTimers < 1) {
      throw FormatException('Concurrency limits must be positive');
    }
  }

  final int maxActiveTimers;

  final Set<String> _http = {};
  final Set<String> _resolutions = {};
  int _timers = 0;

  /// 在途 HTTP 子请求数。
  int get inFlightHttp => _http.length;
  /// 在途宿主解析请求数。
  int get activeResolutions => _resolutions.length;
  /// 活跃脚本 timer 数。
  int get activeTimers => _timers;

  /// 登记一次 HTTP 子请求：只登记所有权、不限制并发，重复登记幂等。
  bool tryAcquireHttp(String requestId) {
    if (_http.contains(requestId)) return true;
    _http.add(requestId);
    return true;
  }

  /// 注销一次 HTTP 子请求登记。
  void releaseHttp(String requestId) => _http.remove(requestId);

  /// 登记一次宿主解析请求：同样只追踪归属，不阻塞。
  bool tryAcquireResolution(String requestId) {
    if (_resolutions.contains(requestId)) return true;
    _resolutions.add(requestId);
    return true;
  }

  /// 注销一次宿主解析登记。
  void releaseResolution(String requestId) => _resolutions.remove(requestId);

  /// 尝试占用一个 timer 名额；超过 [maxActiveTimers] 返回 false，
  /// 防止脚本失控创建海量 timer。
  bool tryAcquireTimer() {
    if (_timers >= maxActiveTimers) return false;
    _timers++;
    return true;
  }

  /// 释放一个 timer 名额，下限钳到 0。
  void releaseTimer() => _timers = math.max(0, _timers - 1);

  /// 代次失效或进程回收时清空全部在途计数。
  void reset() {
    _http.clear();
    _resolutions.clear();
    _timers = 0;
  }
}
