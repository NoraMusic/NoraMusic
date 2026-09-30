import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'scripting/theme_context.dart';
import 'scripting/theme_context_factory.dart';
import 'scripting/lifecycle_hooks.dart';
import 'scripting/lua_runtime.dart';
import 'app_theme.dart';
import 'theme_loader.dart';
import 'theme_package_manager.dart';

/// 脚本化主题的运行时状态
class ScriptedThemeState {
  ScriptedThemeState({
    required this.themeId,
    required this.context,
    required this.lifecycle,
    this.luaRuntime,
  });

  final String themeId;
  final ThemeContext context;
  final ThemeLifecycle lifecycle;
  final LuaThemeRuntime? luaRuntime;

  /// 释放资源
  void dispose() {
    lifecycle.dispose();
    luaRuntime?.dispose();
    if (context is ThemeContextImpl) {
      (context as ThemeContextImpl).dispose();
    }
  }
}

/// 脚本化主题管理器
///
/// 管理主题的 ThemeContext、生命周期和 Lua 运行时
class ScriptedThemeManager {
  ScriptedThemeManager(this.ref);

  final Ref ref;
  ScriptedThemeState? _currentState;

  /// 当前主题的脚本状态
  ScriptedThemeState? get currentState => _currentState;

  /// 激活主题的脚本功能
  ///
  /// [theme] 要激活的主题
  Future<void> activateTheme(AppTheme theme) async {
    debugPrint('🔄 activateTheme called for: ${theme.id} (source: ${theme.source})');

    // 先释放旧主题
    await deactivateCurrentTheme();

    // 如果是内置主题，不需要脚本支持
    if (theme.source == AppThemeSource.builtin) {
      debugPrint('📦 Theme ${theme.id} is builtin, no scripting support needed');
      return;
    }

    try {
      // 从主题包管理器获取已安装主题的目录
      final packageManager = ref.read(themePackageManagerProvider.notifier);
      debugPrint('📋 Loaded themes in package manager: ${packageManager.state.loadedThemes.keys.toList()}');

      var loadedPackage = packageManager.state.loadedThemes[theme.id];

      // 如果主题未加载，尝试从磁盘加载
      if (loadedPackage == null) {
        debugPrint('⚠️ Theme ${theme.id} not loaded yet, attempting to load from disk...');
        final error = await packageManager.loadInstalledTheme(theme.id);
        if (error != null) {
          debugPrint('❌ Failed to load theme ${theme.id}: $error');
          return;
        }
        loadedPackage = packageManager.state.loadedThemes[theme.id];
        if (loadedPackage == null) {
          debugPrint('❌ Theme ${theme.id} still not found after load attempt');
          return;
        }
        debugPrint('✅ Successfully loaded theme ${theme.id} from disk');
      }

      final themeDirectory = loadedPackage.themeDir.path;
      debugPrint('📁 Theme directory: $themeDirectory');

      final context = ThemeContextFactory.create(
        themeDirectory: themeDirectory,
        themeId: theme.id,
        themeVersion: loadedPackage.manifest?.version ?? '1.0.0',
        ref: ref,
      );

      // 创建生命周期管理器
      final lifecycle = ThemeLifecycle(context: context);

      // 检查主题是否有 Lua 脚本
      final scriptPath = '$themeDirectory/main.lua';
      LuaThemeRuntime? luaRuntime;

      final scriptFile = File(scriptPath);
      if (await scriptFile.exists()) {
        debugPrint('🎯 Found Lua script at $scriptPath');
        luaRuntime = LuaThemeRuntime(
          context: context,
          lifecycle: lifecycle,
        );
        await luaRuntime.init(scriptPath);
        debugPrint('✅ Lua runtime initialized for theme ${theme.id}');
      } else {
        debugPrint('ℹ️ No Lua script found for theme ${theme.id}');
      }

      // 保存状态
      _currentState = ScriptedThemeState(
        themeId: theme.id,
        context: context,
        lifecycle: lifecycle,
        luaRuntime: luaRuntime,
      );

      // 初始化生命周期
      await lifecycle.initialize();

      debugPrint('🎨 Theme ${theme.id} scripting activated');
    } catch (e, stackTrace) {
      debugPrint('❌ Failed to activate theme scripting: $e');
      debugPrint('Stack trace: $stackTrace');
      // 不抛出异常，让主题至少可以以非脚本模式运行
    }
  }

  /// 停用当前主题
  Future<void> deactivateCurrentTheme() async {
    if (_currentState == null) return;

    try {
      _currentState!.dispose();
      debugPrint('👋 Theme ${_currentState!.themeId} scripting deactivated');
    } catch (e) {
      debugPrint('⚠️ Error deactivating theme scripting: $e');
    } finally {
      _currentState = null;
    }
  }

  /// 通知曲目变化
  void notifyTrackChange(dynamic track) {
    _currentState?.lifecycle.onTrackChange(track);
  }

  /// 通知播放状态变化
  void notifyPlayStateChange(dynamic state) {
    _currentState?.lifecycle.onPlayStateChange(state);
  }

  /// 通知播放进度变化
  void notifyPositionChange(Duration position) {
    _currentState?.lifecycle.onPositionChange(position);
  }

  /// 通知节拍检测
  void notifyBeat(double intensity) {
    _currentState?.lifecycle.onBeat(intensity);
  }

  /// 更新（每帧调用）
  void update(double dt) {
    _currentState?.lifecycle.update(dt);
  }

  /// 释放所有资源
  void dispose() {
    deactivateCurrentTheme();
  }
}

/// Riverpod Provider
final scriptedThemeManagerProvider = Provider<ScriptedThemeManager>((ref) {
  final manager = ScriptedThemeManager(ref);
  ref.onDispose(manager.dispose);
  return manager;
});
