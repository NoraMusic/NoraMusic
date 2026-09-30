import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';

/// 帧更新管理器
///
/// 提供 60 FPS 的帧更新回调，用于驱动主题中的动画和实时效果
class FrameUpdateManager {
  FrameUpdateManager();

  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  final List<FrameUpdateCallback> _callbacks = [];
  bool _isRunning = false;

  /// 是否正在运行
  bool get isRunning => _isRunning;

  /// 添加帧更新回调
  ///
  /// [callback] 回调函数，参数 dt 是距离上次更新的时间（秒）
  void addCallback(FrameUpdateCallback callback) {
    if (!_callbacks.contains(callback)) {
      _callbacks.add(callback);
    }
  }

  /// 移除帧更新回调
  void removeCallback(FrameUpdateCallback callback) {
    _callbacks.remove(callback);
  }

  /// 开始帧更新循环
  void start() {
    if (_isRunning) return;

    _ticker = Ticker(_onTick);
    _ticker!.start();
    _isRunning = true;
    _lastElapsed = Duration.zero;

    debugPrint('🎬 Frame update loop started');
  }

  /// 停止帧更新循环
  void stop() {
    if (!_isRunning) return;

    _ticker?.stop();
    _ticker?.dispose();
    _ticker = null;
    _isRunning = false;

    debugPrint('⏸️  Frame update loop stopped');
  }

  /// 暂停帧更新
  void pause() {
    _ticker?.muted = true;
  }

  /// 恢复帧更新
  void resume() {
    _ticker?.muted = false;
  }

  /// Ticker 回调
  void _onTick(Duration elapsed) {
    // 计算距离上次更新的时间差（秒）
    final dt = _lastElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastElapsed).inMicroseconds / 1000000.0;

    _lastElapsed = elapsed;

    // 跳过第一帧（dt 为 0）
    if (dt == 0.0) return;

    // 调用所有回调
    for (final callback in List.from(_callbacks)) {
      try {
        callback(dt);
      } catch (e, stackTrace) {
        debugPrint('⚠️ Error in frame update callback: $e');
        debugPrint('Stack trace: $stackTrace');
      }
    }
  }

  /// 清理资源
  void dispose() {
    stop();
    _callbacks.clear();
  }
}

/// 帧更新回调函数类型
///
/// [dt] 距离上次更新的时间（秒）
typedef FrameUpdateCallback = void Function(double dt);
