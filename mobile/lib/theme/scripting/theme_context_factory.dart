import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme_context.dart';
import 'audio_data_provider_impl.dart';
import 'playback_state_provider_impl.dart';
import 'system_info_provider.dart';

/// ThemeContext 工厂
///
/// 创建配置好的 ThemeContext 实例
class ThemeContextFactory {
  /// 创建 ThemeContext
  ///
  /// [themeDirectory] 主题包根目录
  /// [themeId] 主题 ID
  /// [themeVersion] 主题版本
  /// [ref] Riverpod ProviderRef（用于获取服务）
  static ThemeContext create({
    required String themeDirectory,
    required String themeId,
    required String themeVersion,
    required Ref ref,
  }) {
    // 获取数据提供者
    final playbackProvider = ref.read(playbackStateProviderImplProvider);
    final audioProvider = AudioDataProviderFactory.create();
    final systemProvider = SystemInfoProviderImpl(
      startTime: DateTime.now(), // TODO: 从应用启动时间获取
    );

    return ThemeContextImpl(
      themeDirectory: themeDirectory,
      themeId: themeId,
      themeVersion: themeVersion,
      audioProvider: audioProvider,
      playbackProvider: playbackProvider,
      systemProvider: systemProvider,
    );
  }
}

/// ThemeContext Provider
///
/// 提供当前激活主题的 ThemeContext
final themeContextProvider = Provider<ThemeContext?>((ref) {
  // TODO: 从 ThemeController 获取当前主题信息
  // final currentTheme = ref.watch(currentThemeProvider);
  // if (currentTheme == null) return null;
  //
  // return ThemeContextFactory.create(
  //   themeDirectory: currentTheme.directory,
  //   themeId: currentTheme.id,
  //   themeVersion: currentTheme.version,
  //   ref: ref,
  // );

  // 暂时返回 null
  return null;
});

/// 主题上下文状态
///
/// 管理 ThemeContext 的生命周期
class ThemeContextState {
  ThemeContextState({
    required this.context,
    this.luaRuntime,
  });

  final ThemeContext context;
  final dynamic luaRuntime; // LuaThemeRuntime（避免循环依赖）

  /// 释放资源
  void dispose() {
    if (context is ThemeContextImpl) {
      (context as ThemeContextImpl).dispose();
    }
    luaRuntime?.dispose();
  }
}
