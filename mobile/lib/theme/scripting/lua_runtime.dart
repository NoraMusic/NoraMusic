import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lua_dardo/lua.dart';

import 'theme_context.dart';
import 'lifecycle_hooks.dart';
import 'playback_state_provider.dart';

/// Lua 主题运行时
///
/// 负责加载和执行 Lua 脚本，绑定 Theme API 到 Lua 环境
class LuaThemeRuntime {
  LuaThemeRuntime({
    required this.context,
    required this.lifecycle,
  });

  final ThemeContext context;
  final ThemeLifecycle lifecycle;

  LuaState? _lua;
  bool _isInitialized = false;

  /// 是否已初始化
  bool get isInitialized => _isInitialized;

  /// 初始化 Lua 运行时并加载脚本
  ///
  /// [scriptPath] Lua 脚本文件的完整路径
  Future<void> init(String scriptPath) async {
    try {
      // 创建 Lua 状态
      _lua = LuaState.newState();
      _lua!.openLibs();

      // 绑定 Theme API
      _bindThemeAPI();

      // 加载脚本
      await _loadScript(scriptPath);

      // 注册生命周期钩子
      _registerLifecycleHooks();

      _isInitialized = true;
      debugPrint('Lua theme runtime initialized successfully');
    } catch (e, stackTrace) {
      debugPrint('Failed to initialize Lua runtime: $e');
      debugPrint('Stack trace: $stackTrace');
      _isInitialized = false;
      rethrow;
    }
  }

  /// 加载 Lua 脚本文件
  Future<void> _loadScript(String scriptPath) async {
    final file = File(scriptPath);
    if (!await file.exists()) {
      throw Exception('Lua script not found: $scriptPath');
    }

    final scriptContent = await file.readAsString();
    final result = _lua!.loadString(scriptContent);

    if (result != ThreadStatus.luaOk) {
      final error = _lua!.toStr(-1);
      _lua!.pop(1);
      throw Exception('Failed to load Lua script: $error');
    }

    // 执行脚本
    final execResult = _lua!.pCall(0, 0, 0);
    if (execResult != ThreadStatus.luaOk) {
      final error = _lua!.toStr(-1);
      _lua!.pop(1);
      throw Exception('Failed to execute Lua script: $error');
    }
  }

  /// 绑定 Theme API 到 Lua 环境
  void _bindThemeAPI() {
    if (_lua == null) return;

    // 创建 context 全局表
    _lua!.newTable();

    // ===== playback 子表 =====
    _bindPlaybackAPI();

    // ===== audio 子表 =====
    _bindAudioAPI();

    // ===== system 子表 =====
    _bindSystemAPI();

    // 将 context 表设置为全局变量
    _lua!.setGlobal('context');
  }

  /// 绑定 playback API
  void _bindPlaybackAPI() {
    _lua!.newTable();

    // playback.isPlaying
    _lua!.pushDartClosure((ls) {
      ls.pushBoolean(context.playback.isPlaying);
      return 1;
    }, 0);
    _lua!.setField(-2, 'isPlaying');

    // playback.isPaused
    _lua!.pushDartClosure((ls) {
      ls.pushBoolean(context.playback.isPaused);
      return 1;
    }, 0);
    _lua!.setField(-2, 'isPaused');

    // playback.position
    _lua!.pushDartClosure((ls) {
      final pos = context.playback.position;
      ls.pushNumber(pos.inMilliseconds / 1000.0);
      return 1;
    }, 0);
    _lua!.setField(-2, 'position');

    // playback.duration
    _lua!.pushDartClosure((ls) {
      final dur = context.playback.duration;
      ls.pushNumber(dur.inMilliseconds / 1000.0);
      return 1;
    }, 0);
    _lua!.setField(-2, 'duration');

    // playback.progress
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.playback.progress);
      return 1;
    }, 0);
    _lua!.setField(-2, 'progress');

    // playback.currentTrack
    _lua!.pushDartClosure((ls) {
      final track = context.playback.currentTrack;
      if (track == null) {
        ls.pushNil();
        return 1;
      }

      // 创建 track 表
      ls.newTable();
      ls.pushString(track.id);
      ls.setField(-2, 'id');
      ls.pushString(track.name);
      ls.setField(-2, 'name');
      ls.pushString(track.artist);
      ls.setField(-2, 'artist');
      if (track.album != null) {
        ls.pushString(track.album!);
        ls.setField(-2, 'album');
      }
      if (track.coverUrl != null) {
        ls.pushString(track.coverUrl!);
        ls.setField(-2, 'coverUrl');
      }

      return 1;
    }, 0);
    _lua!.setField(-2, 'currentTrack');

    // playback.volume
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.playback.volume);
      return 1;
    }, 0);
    _lua!.setField(-2, 'volume');

    // 设置 playback 表到 context
    _lua!.setField(-2, 'playback');
  }

  /// 绑定 audio API
  void _bindAudioAPI() {
    _lua!.newTable();

    // audio.bass
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.audio.bass);
      return 1;
    }, 0);
    _lua!.setField(-2, 'bass');

    // audio.mid
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.audio.mid);
      return 1;
    }, 0);
    _lua!.setField(-2, 'mid');

    // audio.treble
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.audio.treble);
      return 1;
    }, 0);
    _lua!.setField(-2, 'treble');

    // audio.volume
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.audio.volume);
      return 1;
    }, 0);
    _lua!.setField(-2, 'volume');

    // audio.beatDetected
    _lua!.pushDartClosure((ls) {
      ls.pushBoolean(context.audio.beatDetected);
      return 1;
    }, 0);
    _lua!.setField(-2, 'beatDetected');

    // audio.getSpectrum(fftSize)
    _lua!.pushDartClosure((ls) {
      final fftSize = ls.toInteger(1) ?? 512;
      final spectrum = context.audio.getSpectrum(fftSize: fftSize);

      // 创建 Lua 数组
      ls.newTable();
      for (int i = 0; i < spectrum.length; i++) {
        ls.pushNumber(spectrum[i]);
        ls.rawSetI(-2, i + 1); // Lua 数组从 1 开始
      }

      return 1;
    }, 0);
    _lua!.setField(-2, 'getSpectrum');

    // audio.averageInRange(freqStart, freqEnd)
    _lua!.pushDartClosure((ls) {
      final freqStart = ls.toInteger(1) ?? 0;
      final freqEnd = ls.toInteger(2) ?? 100;
      final avg = context.audio.averageInRange(freqStart, freqEnd);
      ls.pushNumber(avg);
      return 1;
    }, 0);
    _lua!.setField(-2, 'averageInRange');

    // 设置 audio 表到 context
    _lua!.setField(-2, 'audio');
  }

  /// 绑定 system API
  void _bindSystemAPI() {
    _lua!.newTable();

    // system.time
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.system.timestamp / 1000.0);
      return 1;
    }, 0);
    _lua!.setField(-2, 'time');

    // system.elapsedTime
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.system.elapsedTime);
      return 1;
    }, 0);
    _lua!.setField(-2, 'elapsedTime');

    // system.screenWidth
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.system.screenWidth);
      return 1;
    }, 0);
    _lua!.setField(-2, 'screenWidth');

    // system.screenHeight
    _lua!.pushDartClosure((ls) {
      ls.pushNumber(context.system.screenHeight);
      return 1;
    }, 0);
    _lua!.setField(-2, 'screenHeight');

    // system.isDarkMode
    _lua!.pushDartClosure((ls) {
      ls.pushBoolean(context.system.isDarkMode);
      return 1;
    }, 0);
    _lua!.setField(-2, 'isDarkMode');

    // system.isMobile
    _lua!.pushDartClosure((ls) {
      ls.pushBoolean(context.system.isMobile);
      return 1;
    }, 0);
    _lua!.setField(-2, 'isMobile');

    // system.locale
    _lua!.pushDartClosure((ls) {
      ls.pushString(context.system.locale);
      return 1;
    }, 0);
    _lua!.setField(-2, 'locale');

    // 设置 system 表到 context
    _lua!.setField(-2, 'system');
  }

  /// 注册生命周期钩子
  void _registerLifecycleHooks() {
    // onLoad
    lifecycle.onLoad((ctx) {
      _callLuaFunction('onLoad', []);
    });

    // onUpdate
    lifecycle.onUpdateFrame((dt, ctx) {
      _callLuaFunction('onUpdate', [dt]);
    });

    // onTrackChange
    lifecycle.onTrackChanged((track, ctx) {
      if (track != null) {
        _callLuaFunction('onTrackChange', [
          {
            'id': track.id,
            'name': track.name,
            'artist': track.artist,
            'album': track.album,
            'coverUrl': track.coverUrl,
          }
        ]);
      }
    });

    // onPlayStateChange
    lifecycle.onPlayStateChanged((isPlaying, ctx) {
      _callLuaFunction('onPlayStateChange', [isPlaying]);
    });

    // onBeatDetected
    lifecycle.onBeatDetected((intensity, ctx) {
      _callLuaFunction('onBeat', [intensity]);
    });

    // onDispose
    lifecycle.onDisposeTheme((ctx) {
      _callLuaFunction('onDispose', []);
    });
  }

  /// 调用 Lua 函数
  void _callLuaFunction(String functionName, List<dynamic> args) {
    if (!_isInitialized || _lua == null) return;

    try {
      // 获取全局函数
      _lua!.getGlobal(functionName);

      // 检查函数是否存在
      if (_lua!.type(-1) != LuaType.luaFunction) {
        _lua!.pop(1);
        return; // 函数不存在，静默返回
      }

      // 压入参数
      for (final arg in args) {
        _pushValue(arg);
      }

      // 调用函数
      final result = _lua!.pCall(args.length, 0, 0);
      if (result != ThreadStatus.luaOk) {
        final error = _lua!.toStr(-1);
        _lua!.pop(1);
        debugPrint('Error calling Lua function $functionName: $error');
      }
    } catch (e) {
      debugPrint('Exception calling Lua function $functionName: $e');
    }
  }

  /// 将 Dart 值压入 Lua 栈
  void _pushValue(dynamic value) {
    if (value == null) {
      _lua!.pushNil();
    } else if (value is bool) {
      _lua!.pushBoolean(value);
    } else if (value is int) {
      _lua!.pushInteger(value);
    } else if (value is double) {
      _lua!.pushNumber(value);
    } else if (value is String) {
      _lua!.pushString(value);
    } else if (value is Map) {
      // 创建 Lua 表
      _lua!.newTable();
      value.forEach((key, val) {
        _pushValue(val);
        _lua!.setField(-2, key.toString());
      });
    } else if (value is List) {
      // 创建 Lua 数组
      _lua!.newTable();
      for (int i = 0; i < value.length; i++) {
        _pushValue(value[i]);
        _lua!.rawSetI(-2, i + 1);
      }
    } else {
      _lua!.pushNil();
    }
  }

  /// 释放资源
  void dispose() {
    // lua_dardo 0.0.5 不需要显式关闭 LuaState
    // Dart GC 会自动处理资源释放
    _lua = null;
    _isInitialized = false;
  }
}
