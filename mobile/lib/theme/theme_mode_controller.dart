import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 主题模式控制器 —— 管理浅色/深色/跟随系统三种模式。
///
/// 状态持久化到 `LibraryPersistence`,与主题选择分开存储:
/// - 主题选择(`app-theme`)决定用哪套 token
/// - 模式选择(`app-theme-mode`)决定是否启用深色变体
class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'app-theme-mode';

  @override
  ThemeMode build() {
    final persistence = ref.watch(libraryPersistenceProvider);
    final doc = persistence.read(_key);
    if (doc == null) return ThemeMode.system; // 默认跟随系统

    final mode = doc['mode'];
    if (mode is String) {
      switch (mode) {
        case 'light':
          return ThemeMode.light;
        case 'dark':
          return ThemeMode.dark;
        case 'system':
          return ThemeMode.system;
      }
    }
    return ThemeMode.system;
  }

  /// 切换主题模式并持久化。
  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final persistence = ref.read(libraryPersistenceProvider);
    await persistence.write(_key, {'mode': mode.name});
  }
}

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
