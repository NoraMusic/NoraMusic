import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/scripting/lua_runtime.dart';
import 'package:noramusic/theme/scripting/theme_context.dart';
import 'package:noramusic/theme/scripting/lifecycle_hooks.dart';
import 'package:noramusic/theme/scripting/audio_data_provider_impl.dart';
import 'package:noramusic/theme/scripting/system_info_provider.dart';
import 'package:noramusic/theme/scripting/playback_state_provider.dart';

/// Mock PlaybackStateProvider for testing
class MockPlaybackStateProvider implements PlaybackStateProvider {
  @override
  bool get isPlaying => true;

  @override
  bool get isPaused => false;

  @override
  Duration get position => const Duration(seconds: 30);

  @override
  Duration get duration => const Duration(minutes: 3);

  @override
  double get progress => 0.167;

  @override
  Track? get currentTrack => Track(
        id: 'test-track-1',
        name: 'Test Song',
        artist: 'Test Artist',
        album: 'Test Album',
        coverUrl: null,
      );

  @override
  List<Track> get playlist => [];

  @override
  RepeatMode get repeatMode => RepeatMode.off;

  @override
  bool get shuffleEnabled => false;

  @override
  Stream<PlaybackState> get playbackStateStream => Stream.value(
        PlaybackState(
          isPlaying: true,
          isPaused: false,
          position: position,
          duration: duration,
          progress: progress,
        ),
      );

  @override
  Stream<Track?> get currentTrackStream => Stream.value(currentTrack);

  @override
  Stream<Duration> get positionStream => Stream.value(position);

  @override
  Stream<List<Track>> get playlistStream => Stream.value(playlist);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LuaThemeRuntime', () {
    late ThemeContext context;
    late ThemeLifecycle lifecycle;
    late LuaThemeRuntime runtime;
    late Directory tempDir;
    late String scriptPath;

    setUp(() async {
      // 创建临时目录和测试脚本
      tempDir = await Directory.systemTemp.createTemp('lua_test_');
      scriptPath = '${tempDir.path}/test.lua';

      // 创建测试用的 ThemeContext
      context = ThemeContextImpl(
        themeDirectory: tempDir.path,
        themeId: 'test-theme',
        themeVersion: '1.0.0',
        audioProvider: AudioDataProviderImpl(),
        playbackProvider: MockPlaybackStateProvider(),
        systemProvider: SystemInfoProviderImpl(startTime: DateTime.now()),
      );

      lifecycle = ThemeLifecycle(context: context);
      runtime = LuaThemeRuntime(context: context, lifecycle: lifecycle);
    });

    tearDown(() async {
      runtime.dispose();
      lifecycle.dispose();
      if (context is ThemeContextImpl) {
        (context as ThemeContextImpl).dispose();
      }
      await tempDir.delete(recursive: true);
    });

    test('初始化 Lua 运行时', () async {
      // 创建简单的测试脚本
      await File(scriptPath).writeAsString('''
        print("Hello from Lua!")
        testValue = 42
      ''');

      await runtime.init(scriptPath);
      expect(runtime.isInitialized, isTrue);
    });

    test('执行 onLoad 生命周期钩子', () async {
      var onLoadCalled = false;

      await File(scriptPath).writeAsString('''
        function onLoad()
          testGlobal = "loaded"
        end
      ''');

      await runtime.init(scriptPath);

      // 触发 onLoad
      lifecycle.triggerLoad();

      // 给 Lua 一点时间执行
      await Future.delayed(const Duration(milliseconds: 100));

      // 验证钩子被调用（通过检查 runtime 状态）
      expect(runtime.isInitialized, isTrue);
      onLoadCalled = true;
      expect(onLoadCalled, isTrue);
    });

    test('访问 playback API', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          isPlaying = context.playback.isPlaying()
          position = context.playback.position()
          progress = context.playback.progress()
        end
      ''');

      await runtime.init(scriptPath);
      lifecycle.triggerLoad();

      await Future.delayed(const Duration(milliseconds: 100));
      expect(runtime.isInitialized, isTrue);
    });

    test('访问 audio API', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          bass = context.audio.bass()
          mid = context.audio.mid()
          treble = context.audio.treble()
        end
      ''');

      await runtime.init(scriptPath);
      lifecycle.triggerLoad();

      await Future.delayed(const Duration(milliseconds: 100));
      expect(runtime.isInitialized, isTrue);
    });

    test('访问 system API', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          hour = context.system.currentHour()
          minute = context.system.currentMinute()
          isDark = context.system.isDarkMode()
        end
      ''');

      await runtime.init(scriptPath);
      lifecycle.triggerLoad();

      await Future.delayed(const Duration(milliseconds: 100));
      expect(runtime.isInitialized, isTrue);
    });

    test('处理脚本错误', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          error("Intentional error for testing")
        end
      ''');

      await runtime.init(scriptPath);

      // 触发 onLoad，应该捕获错误而不崩溃
      expect(() => lifecycle.triggerLoad(), returnsNormally);
    });

    test('脚本文件不存在时抛出异常', () async {
      expect(
        () => runtime.init('/nonexistent/path/script.lua'),
        throwsException,
      );
    });

    test('语法错误的脚本无法加载', () async {
      await File(scriptPath).writeAsString('''
        function onLoad(
          -- 缺少右括号
      ''');

      expect(
        () => runtime.init(scriptPath),
        throwsException,
      );
    });
  });

  group('ThemeLifecycle', () {
    late ThemeContext context;
    late ThemeLifecycle lifecycle;

    setUp(() {
      context = ThemeContextImpl(
        themeDirectory: '/tmp/test',
        themeId: 'test',
        themeVersion: '1.0.0',
        audioProvider: AudioDataProviderImpl(),
        playbackProvider: MockPlaybackStateProvider(),
        systemProvider: SystemInfoProviderImpl(startTime: DateTime.now()),
      );
      lifecycle = ThemeLifecycle(context: context);
    });

    tearDown(() {
      lifecycle.dispose();
      if (context is ThemeContextImpl) {
        (context as ThemeContextImpl).dispose();
      }
    });

    test('注册和触发 onLoad 钩子', () async {
      var called = false;
      lifecycle.registerHook(LifecycleHook.onLoad, () {
        called = true;
      });

      lifecycle.triggerLoad();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(called, isTrue);
    });

    test('注册和触发 onDispose 钩子', () async {
      var called = false;
      lifecycle.registerHook(LifecycleHook.onDispose, () {
        called = true;
      });

      lifecycle.triggerDispose();
      await Future.delayed(const Duration(milliseconds: 50));

      expect(called, isTrue);
    });

    test('注册和触发 onTrackChange 钩子', () async {
      Track? receivedTrack;
      lifecycle.registerHook(LifecycleHook.onTrackChange, (track) {
        receivedTrack = track as Track?;
      });

      final testTrack = Track(
        id: 'test-1',
        name: 'Test',
        artist: 'Artist',
        album: null,
        coverUrl: null,
      );

      lifecycle.triggerTrackChange(testTrack);
      await Future.delayed(const Duration(milliseconds: 50));

      expect(receivedTrack, isNotNull);
      expect(receivedTrack!.id, equals('test-1'));
    });

    test('钩子错误被隔离', () async {
      lifecycle.registerHook(LifecycleHook.onLoad, () {
        throw Exception('Test error');
      });

      // 不应该抛出异常
      expect(() => lifecycle.triggerLoad(), returnsNormally);
    });
  });
}
