import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lua_dardo/lua.dart';

import 'theme_context.dart';
import 'lifecycle_hooks.dart';
import 'playback_state_provider.dart';
import 'frame_update_manager.dart';
import '../rendering/particle_system.dart';
import '../rendering/shader_effect.dart';
import '../components/widget_builder.dart';
import '../components/component_context.dart';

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
  FrameUpdateManager? _frameUpdateManager;

  // Lua 注册表索引常量
  static const int _registryIndex = -10000;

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

      // 启动帧更新循环
      _startFrameUpdateLoop();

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

    debugPrint('📄 Loading script from: $scriptPath');
    final scriptContent = await file.readAsString();
    debugPrint('📄 Script length: ${scriptContent.length} bytes');

    try {
      // 使用 load 方法直接调用，提供简短的 chunk 名称
      final scriptBytes = utf8.encode(scriptContent) as Uint8List;
      final result = _lua!.load(scriptBytes, 'main.lua', 'bt');
      debugPrint('📄 load result: $result');

      if (result != ThreadStatus.luaOk) {
        // 检查栈是否有错误信息
        if (_lua!.getTop() > 0) {
          final error = _lua!.toStr(-1) ?? 'Unknown error';
          _lua!.pop(1);
          throw Exception('Failed to load Lua script: $error');
        } else {
          throw Exception('Failed to load Lua script: $result');
        }
      }

      // 执行脚本
      debugPrint('📄 Executing script...');
      final execResult = _lua!.pCall(0, 0, 0);
      debugPrint('📄 pCall result: $execResult');

      if (execResult != ThreadStatus.luaOk) {
        if (_lua!.getTop() > 0) {
          final error = _lua!.toStr(-1) ?? 'Unknown error';
          _lua!.pop(1);
          throw Exception('Failed to execute Lua script: $error');
        } else {
          throw Exception('Failed to execute Lua script: $execResult');
        }
      }

      debugPrint('📄 Script executed successfully');
    } catch (e, stackTrace) {
      debugPrint('📄 Exception during script loading: $e');
      debugPrint('📄 Stack trace: $stackTrace');
      rethrow;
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

    // ===== 渲染工具 =====
    _bindRenderingAPI();

    // ===== 组件注册 =====
    _bindComponentAPI();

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
      final fftSize = ls.toInteger(1);
      final spectrum = context.audio.getSpectrum(fftSize: fftSize ?? 512);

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
      final freqStart = ls.toInteger(1);
      final freqEnd = ls.toInteger(2);
      final avg = context.audio.averageInRange(freqStart ?? 0, freqEnd ?? 100);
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

  /// 绑定渲染工具 API
  void _bindRenderingAPI() {
    // createVisualizer(style, options)
    _lua!.pushDartClosure((ls) {
      // 参数 1: style (string)
      final style = ls.toStr(1);
      if (style == null) {
        ls.pushNil();
        return 1;
      }

      // 参数 2: options (table, optional)
      Map<String, dynamic>? options;
      if (ls.type(2) == LuaType.luaTable) {
        options = _parseTable(ls, 2);
      }

      try {
        final widget = context.createVisualizer(
          style: style,
          options: options,
        );

        // 返回一个 Lua 表来代表 Widget
        // 注意：实际的 Widget 对象不能直接传递到 Lua
        // 这里返回一个标识符，稍后可以通过 registerWidget 使用
        ls.newTable();
        ls.pushString('visualizer');
        ls.setField(-2, 'type');
        ls.pushString(style);
        ls.setField(-2, 'style');

        // 将 Widget 存储到内部注册表
        final widgetId = 'visualizer_${DateTime.now().millisecondsSinceEpoch}';
        context.registerWidget(widgetId, (_) => widget);
        ls.pushString(widgetId);
        ls.setField(-2, 'id');

        return 1;
      } catch (e) {
        debugPrint('Error creating visualizer: $e');
        ls.pushNil();
        return 1;
      }
    }, 0);
    _lua!.setField(-2, 'createVisualizer');

    // createParticles(config)
    _lua!.pushDartClosure((ls) {
      // 解析配置表
      if (ls.type(1) != LuaType.luaTable) {
        debugPrint('createParticles: config must be a table');
        ls.pushNil();
        return 1;
      }

      final config = _parseTable(ls, 1);

      try {
        // 异步创建粒子系统，但这里需要同步返回
        // 因此返回一个包含配置的表，实际的 ParticleSystem 创建推迟到使用时
        ls.newTable();
        ls.pushString('particles');
        ls.setField(-2, 'type');

        // 存储配置供后续使用
        final particleId = 'particles_${DateTime.now().millisecondsSinceEpoch}';
        ls.pushString(particleId);
        ls.setField(-2, 'id');

        // 异步创建粒子系统并注册
        _createAndRegisterParticles(particleId, config);

        return 1;
      } catch (e) {
        debugPrint('Error creating particles: $e');
        ls.pushNil();
        return 1;
      }
    }, 0);
    _lua!.setField(-2, 'createParticles');

    // createShader(fragmentPath)
    _lua!.pushDartClosure((ls) {
      final fragmentPath = ls.toStr(1);
      if (fragmentPath == null) {
        debugPrint('createShader: fragmentPath is required');
        ls.pushNil();
        return 1;
      }

      try {
        // 异步创建 Shader 效果
        final shaderId = 'shader_${DateTime.now().millisecondsSinceEpoch}';
        _createAndRegisterShader(shaderId, fragmentPath);

        // 返回 Shader 对象表
        ls.newTable();
        ls.pushString('shader');
        ls.setField(-2, 'type');
        ls.pushString(shaderId);
        ls.setField(-2, 'id');
        ls.pushString(fragmentPath);
        ls.setField(-2, 'path');

        // 添加 setFloat, setVec2, setColor 方法占位符
        // 实际实现需要通过 metatable 绑定
        return 1;
      } catch (e) {
        debugPrint('Error creating shader: $e');
        ls.pushNil();
        return 1;
      }
    }, 0);
    _lua!.setField(-2, 'createShader');
  }

  /// 异步创建 Shader 并注册到 context
  Future<void> _createAndRegisterShader(String id, String fragmentPath) async {
    try {
      final shader = await context.createShader(fragmentPath);

      // 注册为 Widget
      context.registerWidget(id, (ctx) {
        return ShaderEffectWidget(shaderEffect: shader);
      });
    } catch (e) {
      debugPrint('Failed to create shader: $e');
    }
  }

  /// 绑定组件注册 API
  void _bindComponentAPI() {
    // registerComponent(id, builderFunction)
    _lua!.pushDartClosure((ls) {
      final componentId = ls.toStr(1);
      if (componentId == null) {
        debugPrint('registerComponent: componentId is required');
        return 0;
      }

      // 参数 2: Lua 函数（builder）
      if (ls.type(2) != LuaType.luaFunction) {
        debugPrint('registerComponent: builder must be a function');
        return 0;
      }

      // 保存 Lua 函数引用
      ls.pushValue(2); // 复制函数到栈顶
      final funcRef = ls.ref(_registryIndex); // 保存引用

      // 注册组件构建器
      context.registerWidget(componentId, (buildContext) {
        // 调用 Lua 函数获取 Widget 描述
        final widgetDesc = _callLuaComponentBuilder(funcRef, {});

        if (widgetDesc == null) {
          return const SizedBox(); // 空 Widget
        }

        // 创建 ComponentContext
        final componentContext = ComponentContextBuilder()
            .withFlutterContext(buildContext)
            .withThemeContext(context)
            .withComponentId(componentId)
            .build();

        // 从描述创建 Widget
        try {
          final factory = WidgetFactory(
            eventCallbackHandler: _handleLuaCallback,
          );
          return factory.createFromDescription(widgetDesc, componentContext);
        } catch (e) {
          debugPrint('Error building component $componentId: $e');
          return Container(
            padding: const EdgeInsets.all(16),
            child: Text('Error: $e'),
          );
        }
      });

      debugPrint('✅ Registered component: $componentId');
      return 0;
    }, 0);
    _lua!.setField(-2, 'registerComponent');

    // replaceComponent(id, builderFunction) - 别名
    _lua!.pushDartClosure((ls) {
      final componentId = ls.toStr(1);
      if (componentId == null) {
        debugPrint('replaceComponent: componentId is required');
        return 0;
      }

      if (ls.type(2) != LuaType.luaFunction) {
        debugPrint('replaceComponent: builder must be a function');
        return 0;
      }

      ls.pushValue(2);
      final funcRef = ls.ref(_registryIndex);

      context.replaceWidget(componentId, (buildContext) {
        final widgetDesc = _callLuaComponentBuilder(funcRef, {});

        if (widgetDesc == null) {
          return const SizedBox();
        }

        final componentContext = ComponentContextBuilder()
            .withFlutterContext(buildContext)
            .withThemeContext(context)
            .withComponentId(componentId)
            .build();

        try {
          final factory = WidgetFactory(
            eventCallbackHandler: _handleLuaCallback,
          );
          return factory.createFromDescription(widgetDesc, componentContext);
        } catch (e) {
          debugPrint('Error building component $componentId: $e');
          return Container(
            padding: const EdgeInsets.all(16),
            child: Text('Error: $e'),
          );
        }
      });

      debugPrint('✅ Replaced component: $componentId');
      return 0;
    }, 0);
    _lua!.setField(-2, 'replaceComponent');
  }

  /// 调用 Lua 组件构建器函数
  Map<String, dynamic>? _callLuaComponentBuilder(
    int funcRef,
    Map<String, dynamic> props,
  ) {
    if (_lua == null) return null;

    try {
      // 获取函数引用
      _lua!.rawGetI(_registryIndex, funcRef);

      // 检查是否是函数
      if (_lua!.type(-1) != LuaType.luaFunction) {
        _lua!.pop(1);
        return null;
      }

      // 推送 props 参数
      _pushValue(props);

      // 调用函数
      final result = _lua!.pCall(1, 1, 0);
      if (result != ThreadStatus.luaOk) {
        final error = _lua!.toStr(-1);
        _lua!.pop(1);
        debugPrint('Error calling Lua builder: $error');
        return null;
      }

      // 解析返回值（应该是一个 table）
      if (_lua!.type(-1) == LuaType.luaTable) {
        final desc = _parseTable(_lua!, -1);
        _lua!.pop(1);
        return desc;
      }

      _lua!.pop(1);
      return null;
    } catch (e) {
      debugPrint('Exception calling Lua builder: $e');
      return null;
    }
  }

  /// 异步创建粒子系统并注册到 context
  Future<void> _createAndRegisterParticles(
      String id, Map<String, dynamic> config) async {
    try {
      if (context is ThemeContextImpl) {
        final particles =
            await (context as ThemeContextImpl).createParticlesFromMap(config);

        // 注册为 Widget
        context.registerWidget(id, (ctx) {
          return ParticleSystemWidget(particleSystem: particles);
        });
      }
    } catch (e) {
      debugPrint('Failed to create particles: $e');
    }
  }

  /// 解析 Lua 表为 Dart Map
  Map<String, dynamic> _parseTable(LuaState ls, int index) {
    final result = <String, dynamic>{};

    // 将索引转换为绝对索引
    final absIndex = ls.absIndex(index);

    // 遍历表
    ls.pushNil(); // 第一个 key
    while (ls.next(absIndex) != 0) {
      // 栈：... table ... key value
      final key = ls.toStr(-2);
      if (key != null) {
        final valueType = ls.type(-1);
        switch (valueType) {
          case LuaType.luaBoolean:
            result[key] = ls.toBoolean(-1);
            break;
          case LuaType.luaNumber:
            final num = ls.toNumber(-1);
            // 检查是否为整数
            if (num == num.toInt().toDouble()) {
              result[key] = num.toInt();
            } else {
              result[key] = num;
            }
            break;
          case LuaType.luaString:
            final str = ls.toStr(-1);
            if (str != null) {
              result[key] = str;
            }
            break;
          case LuaType.luaTable:
            // 递归解析嵌套表
            result[key] = _parseTable(ls, -1);
            break;
          default:
            break;
        }
      }
      ls.pop(1); // 弹出 value，保留 key 用于下次迭代
    }

    return result;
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

  /// 处理 Lua 事件回调
  void _handleLuaCallback(dynamic callbackRef, Map<String, dynamic> eventData) {
    if (_lua == null || !_isInitialized) {
      debugPrint('Cannot handle callback: Lua runtime not initialized');
      return;
    }

    // callbackRef 可能是函数引用（int）或函数名（String）
    if (callbackRef is int) {
      _callLuaFunctionByRef(callbackRef, eventData);
    } else if (callbackRef is String) {
      _callLuaFunctionByName(callbackRef, eventData);
    } else {
      debugPrint('Invalid callback reference type: ${callbackRef.runtimeType}');
    }
  }

  /// 通过引用调用 Lua 函数
  void _callLuaFunctionByRef(int funcRef, Map<String, dynamic> eventData) {
    try {
      // 获取函数引用
      _lua!.rawGetI(_registryIndex, funcRef);

      // 检查是否是函数
      if (_lua!.type(-1) != LuaType.luaFunction) {
        _lua!.pop(1);
        debugPrint('Invalid function reference: $funcRef');
        return;
      }

      // 推送事件数据作为参数
      _pushValue(eventData);

      // 调用函数
      final result = _lua!.pCall(1, 0, 0);
      if (result != ThreadStatus.luaOk) {
        final error = _lua!.toStr(-1);
        _lua!.pop(1);
        debugPrint('Error calling Lua callback: $error');
      }
    } catch (e) {
      debugPrint('Exception calling Lua callback by ref: $e');
    }
  }

  /// 通过名称调用 Lua 函数
  void _callLuaFunctionByName(String funcName, Map<String, dynamic> eventData) {
    try {
      // 获取全局函数
      _lua!.getGlobal(funcName);

      // 检查是否是函数
      if (_lua!.type(-1) != LuaType.luaFunction) {
        _lua!.pop(1);
        debugPrint('Function not found: $funcName');
        return;
      }

      // 推送事件数据作为参数
      _pushValue(eventData);

      // 调用函数
      final result = _lua!.pCall(1, 0, 0);
      if (result != ThreadStatus.luaOk) {
        final error = _lua!.toStr(-1);
        _lua!.pop(1);
        debugPrint('Error calling Lua callback: $error');
      }
    } catch (e) {
      debugPrint('Exception calling Lua callback by name: $e');
    }
  }

  /// 启动帧更新循环
  void _startFrameUpdateLoop() {
    _frameUpdateManager = FrameUpdateManager();
    _frameUpdateManager!.addCallback(_onFrameUpdate);
    _frameUpdateManager!.start();
  }

  /// 帧更新回调
  void _onFrameUpdate(double dt) {
    if (_lua == null || !_isInitialized) return;

    try {
      // 调用 Lua 的 onUpdate 函数
      _lua!.getGlobal('onUpdate');

      // 检查是否存在该函数
      if (_lua!.type(-1) != LuaType.luaFunction) {
        _lua!.pop(1);
        return;
      }

      // 推送 dt 参数
      _lua!.pushNumber(dt);

      // 调用函数
      final result = _lua!.pCall(1, 0, 0);
      if (result != ThreadStatus.luaOk) {
        final error = _lua!.toStr(-1);
        _lua!.pop(1);
        debugPrint('Error in onUpdate: $error');
      }
    } catch (e) {
      debugPrint('Exception in frame update: $e');
    }
  }

  /// 暂停帧更新
  void pauseFrameUpdate() {
    _frameUpdateManager?.pause();
  }

  /// 恢复帧更新
  void resumeFrameUpdate() {
    _frameUpdateManager?.resume();
  }

  /// 释放资源
  void dispose() {
    // 停止帧更新循环
    _frameUpdateManager?.dispose();
    _frameUpdateManager = null;

    // lua_dardo 0.0.5 不需要显式关闭 LuaState
    // Dart GC 会自动处理资源释放
    _lua = null;
    _isInitialized = false;
  }
}
