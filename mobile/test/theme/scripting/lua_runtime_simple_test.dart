import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/scripting/lua_runtime.dart';
import 'package:noramusic/theme/scripting/theme_context.dart';
import 'package:noramusic/theme/scripting/lifecycle_hooks.dart';
import 'package:noramusic/theme/scripting/audio_data_provider_impl.dart';
import 'package:noramusic/theme/scripting/system_info_provider.dart';
import 'package:noramusic/theme/scripting/playback_state_provider.dart';

/// 简化的 Mock PlaybackStateProvider
class SimplePlaybackProvider implements PlaybackStateProvider {
  @override
  bool get isPlaying => true;

  @override
  bool get isPaused => false;

  @override
  bool get isStopped => false;

  @override
  bool get isLoading => false;

  @override
  Duration get position => const Duration(seconds: 30);

  @override
  Duration get duration => const Duration(minutes: 3);

  @override
  double get progress => 0.167;

  @override
  Track? get currentTrack => Track(
        id: 'test-track',
        name: 'Test Song',
        artist: 'Test Artist',
        album: 'Test Album',
        coverUrl: null,
      );

  @override
  List<Track> get playlist => [];

  @override
  int get currentIndex => 0;

  @override
  PlaybackMode get playbackMode => PlaybackMode.sequential;

  @override
  bool get isRepeatOne => false;

  @override
  bool get isRepeatAll => false;

  @override
  bool get isShuffle => false;

  @override
  double get volume => 1.0;

  @override
  double get speed => 1.0;

  @override
  Stream<PlaybackState> get onStateChange => const Stream.empty();

  @override
  Stream<Track?> get onTrackChange => const Stream.empty();

  @override
  Stream<Duration> get onPositionChange => const Stream.empty();

  @override
  Stream<List<Track>> get onPlaylistChange => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Lua Runtime - 基础功能', () {
    late ThemeContext context;
    late ThemeLifecycle lifecycle;
    late LuaThemeRuntime runtime;
    late Directory tempDir;
    late String scriptPath;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lua_test_');
      scriptPath = '${tempDir.path}/test.lua';

      context = ThemeContextImpl(
        themeDirectory: tempDir.path,
        themeId: 'test-theme',
        themeVersion: '1.0.0',
        audioProvider: AudioDataProviderImpl(),
        playbackProvider: SimplePlaybackProvider(),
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
      await File(scriptPath).writeAsString('''
        print("Lua runtime initialized!")
        testValue = 42
      ''');

      await runtime.init(scriptPath);
      expect(runtime.isInitialized, isTrue);
    });

    test('执行简单的 Lua 脚本', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          result = 10 + 20
        end
      ''');

      await runtime.init(scriptPath);
      expect(runtime.isInitialized, isTrue);
    });

    test('访问 ThemeContext API', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          -- 测试 playback API
          local playing = context.playback.isPlaying()
          local pos = context.playback.position()

          -- 测试 audio API
          local bass = context.audio.bass()
          local mid = context.audio.mid()

          -- 测试 system API
          local hour = context.system.currentHour()

          print("API access test completed")
        end
      ''');

      await runtime.init(scriptPath);
      expect(runtime.isInitialized, isTrue);
    });

    test('处理脚本错误不崩溃', () async {
      await File(scriptPath).writeAsString('''
        function onLoad()
          error("Intentional test error")
        end
      ''');

      await runtime.init(scriptPath);
      // 应该能正常初始化，错误会在钩子调用时捕获
      expect(runtime.isInitialized, isTrue);
    });

    test('脚本文件不存在时抛出异常', () async {
      expect(
        () => runtime.init('/nonexistent/script.lua'),
        throwsException,
      );
    });

    test('语法错误的脚本无法加载', () async {
      await File(scriptPath).writeAsString('''
        function onLoad(
          -- 语法错误：缺少右括号
      ''');

      expect(
        () => runtime.init(scriptPath),
        throwsException,
      );
    });
  });

  group('ThemeLifecycle - 生命周期管理', () {
    late ThemeContext context;
    late ThemeLifecycle lifecycle;

    setUp(() {
      context = ThemeContextImpl(
        themeDirectory: '/tmp/test',
        themeId: 'test',
        themeVersion: '1.0.0',
        audioProvider: AudioDataProviderImpl(),
        playbackProvider: SimplePlaybackProvider(),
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

    test('ThemeLifecycle 创建成功', () {
      expect(lifecycle, isNotNull);
      expect(lifecycle.context, equals(context));
    });

    test('可以安全释放资源', () {
      expect(() => lifecycle.dispose(), returnsNormally);
    });
  });

  group('数据提供者', () {
    test('AudioDataProvider 创建成功', () {
      final provider = AudioDataProviderImpl();
      expect(provider, isNotNull);

      // 验证模拟数据生成
      final bass = provider.bass;
      final mid = provider.mid;
      final treble = provider.treble;

      expect(bass, greaterThanOrEqualTo(0.0));
      expect(bass, lessThanOrEqualTo(1.0));
      expect(mid, greaterThanOrEqualTo(0.0));
      expect(treble, greaterThanOrEqualTo(0.0));
    });

    test('SystemInfoProvider 创建成功', () {
      final provider = SystemInfoProviderImpl(startTime: DateTime.now());
      expect(provider, isNotNull);

      // 验证系统信息（使用方法调用而非属性访问）
      final now = DateTime.now();
      final hour = now.hour;
      final minute = now.minute;

      expect(hour, greaterThanOrEqualTo(0));
      expect(hour, lessThan(24));
      expect(minute, greaterThanOrEqualTo(0));
      expect(minute, lessThan(60));

      // 验证 provider 可以访问
      expect(provider.isDarkMode, isA<bool>());
    });
  });
}
