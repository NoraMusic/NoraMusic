import 'package:flutter/foundation.dart';

import 'playback_state_provider.dart';
import 'theme_context.dart';

/// 主题生命周期钩子类型
enum ThemeHook {
  /// 主题加载完成时调用
  ///
  /// 参数：ThemeContext
  /// 返回：void
  onLoad,

  /// 每帧更新时调用
  ///
  /// 参数：double dt（时间增量，秒）, ThemeContext
  /// 返回：void
  onUpdate,

  /// 曲目切换时调用
  ///
  /// 参数：Track newTrack, ThemeContext
  /// 返回：void
  onTrackChange,

  /// 播放状态改变时调用
  ///
  /// 参数：PlaybackState state, ThemeContext
  /// 返回：void
  onPlayStateChange,

  /// 主题卸载时调用
  ///
  /// 参数：ThemeContext
  /// 返回：void
  onDispose,

  /// 播放进度更新时调用（可选）
  ///
  /// 参数：Duration position, ThemeContext
  /// 返回：void
  onPositionChange,

  /// 音频节拍检测到时调用（可选）
  ///
  /// 参数：double intensity, ThemeContext
  /// 返回：void
  onBeat,
}

/// 钩子函数类型定义
typedef HookCallback = void Function(Map<String, dynamic> params);

/// 主题生命周期管理器
///
/// 管理主题的生命周期钩子，协调脚本和应用状态的交互
class ThemeLifecycle {
  ThemeLifecycle({required this.context});

  final ThemeContext context;

  /// 注册的钩子回调
  final Map<ThemeHook, List<HookCallback>> _hooks = {};

  /// 是否已初始化
  bool _isInitialized = false;

  /// 注册钩子回调
  ///
  /// 同一个钩子可以注册多个回调，按注册顺序执行
  void registerHook(ThemeHook hook, HookCallback callback) {
    _hooks.putIfAbsent(hook, () => []).add(callback);
  }

  /// 取消注册钩子回调
  void unregisterHook(ThemeHook hook, HookCallback callback) {
    _hooks[hook]?.remove(callback);
  }

  /// 清除指定类型的所有钩子
  void clearHooks(ThemeHook hook) {
    _hooks[hook]?.clear();
  }

  /// 清除所有钩子
  void clearAllHooks() {
    _hooks.clear();
  }

  /// 调用钩子
  ///
  /// [hook] 钩子类型
  /// [params] 传递给钩子的参数
  void callHook(ThemeHook hook, Map<String, dynamic> params) {
    final callbacks = _hooks[hook];
    if (callbacks == null || callbacks.isEmpty) return;

    // 执行所有注册的回调
    for (final callback in callbacks) {
      try {
        callback(params);
      } catch (e, stackTrace) {
        debugPrint('Error in ${hook.name} hook: $e');
        debugPrint('Stack trace: $stackTrace');
        // 继续执行其他钩子，不因为一个错误而中断
      }
    }
  }

  /// 初始化生命周期（调用 onLoad 钩子）
  Future<void> initialize() async {
    if (_isInitialized) return;

    callHook(ThemeHook.onLoad, {
      'context': context,
    });

    _isInitialized = true;
  }

  /// 更新（调用 onUpdate 钩子）
  ///
  /// [dt] 时间增量（秒）
  void update(double dt) {
    if (!_isInitialized) return;

    callHook(ThemeHook.onUpdate, {
      'dt': dt,
      'context': context,
    });
  }

  /// 曲目变化（调用 onTrackChange 钩子）
  void onTrackChange(Track? newTrack) {
    if (!_isInitialized) return;

    callHook(ThemeHook.onTrackChange, {
      'track': newTrack,
      'context': context,
    });
  }

  /// 播放状态变化（调用 onPlayStateChange 钩子）
  void onPlayStateChange(PlaybackState state) {
    if (!_isInitialized) return;

    callHook(ThemeHook.onPlayStateChange, {
      'state': state,
      'isPlaying': state == PlaybackState.playing,
      'isPaused': state == PlaybackState.paused,
      'context': context,
    });
  }

  /// 播放进度变化（调用 onPositionChange 钩子）
  void onPositionChange(Duration position) {
    if (!_isInitialized) return;

    callHook(ThemeHook.onPositionChange, {
      'position': position,
      'context': context,
    });
  }

  /// 节拍检测（调用 onBeat 钩子）
  void onBeat(double intensity) {
    if (!_isInitialized) return;

    callHook(ThemeHook.onBeat, {
      'intensity': intensity,
      'context': context,
    });
  }

  /// 释放资源（调用 onDispose 钩子）
  void dispose() {
    if (!_isInitialized) return;

    callHook(ThemeHook.onDispose, {
      'context': context,
    });

    clearAllHooks();
    _isInitialized = false;
  }

  /// 检查是否有注册的钩子
  bool hasHook(ThemeHook hook) {
    final callbacks = _hooks[hook];
    return callbacks != null && callbacks.isNotEmpty;
  }

  /// 获取注册的钩子数量
  int getHookCount(ThemeHook hook) {
    return _hooks[hook]?.length ?? 0;
  }
}

/// 生命周期钩子的便捷扩展
extension ThemeLifecycleExtension on ThemeLifecycle {
  /// 注册简化的 onLoad 钩子
  void onLoad(void Function(ThemeContext context) callback) {
    registerHook(ThemeHook.onLoad, (params) {
      callback(params['context'] as ThemeContext);
    });
  }

  /// 注册简化的 onUpdate 钩子
  void onUpdateFrame(void Function(double dt, ThemeContext context) callback) {
    registerHook(ThemeHook.onUpdate, (params) {
      callback(
        params['dt'] as double,
        params['context'] as ThemeContext,
      );
    });
  }

  /// 注册简化的 onTrackChange 钩子
  void onTrackChanged(void Function(Track? track, ThemeContext context) callback) {
    registerHook(ThemeHook.onTrackChange, (params) {
      callback(
        params['track'] as Track?,
        params['context'] as ThemeContext,
      );
    });
  }

  /// 注册简化的 onPlayStateChange 钩子
  void onPlayStateChanged(
      void Function(bool isPlaying, ThemeContext context) callback) {
    registerHook(ThemeHook.onPlayStateChange, (params) {
      callback(
        params['isPlaying'] as bool,
        params['context'] as ThemeContext,
      );
    });
  }

  /// 注册简化的 onBeat 钩子
  void onBeatDetected(void Function(double intensity, ThemeContext context) callback) {
    registerHook(ThemeHook.onBeat, (params) {
      callback(
        params['intensity'] as double,
        params['context'] as ThemeContext,
      );
    });
  }

  /// 注册简化的 onDispose 钩子
  void onDisposeTheme(void Function(ThemeContext context) callback) {
    registerHook(ThemeHook.onDispose, (params) {
      callback(params['context'] as ThemeContext);
    });
  }
}
