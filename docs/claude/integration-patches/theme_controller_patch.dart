// 在 theme_controller.dart 顶部添加导入
import 'scripted_theme_manager.dart';

// 在 ThemeController 类中添加字段
class ThemeController extends Notifier<ThemeState> {
  // 添加这个字段
  ScriptedThemeManager? _scriptManager;

  @override
  ThemeState build() {
    // 初始化脚本管理器
    _scriptManager = ref.read(scriptedThemeManagerProvider);

    final repository = ref.read(themeRepositoryProvider);
    final installed = _loadInstalled(repository);
    final active = _restoreActive(repository, installed);

    // 异步激活主题脚本（不阻塞启动）
    Future.microtask(() async {
      try {
        await _scriptManager?.activateTheme(active);
      } catch (e) {
        debugPrint('⚠️ Failed to activate theme scripting on startup: $e');
      }
    });

    return ThemeState(
      active: active,
      installed: installed,
    );
  }

  Future<void> activate(String id) async {
    final target = ThemeRegistry.find(id, state.installed);
    if (target == null) {
      state = state.copyWith(error: '主题不存在: $id');
      return;
    }
    if (target.id == state.active.id) return;

    state = state.copyWith(active: target, isTransitioning: true, error: null);

    // 激活主题脚本
    try {
      await _scriptManager?.activateTheme(target);
    } catch (e) {
      debugPrint('⚠️ Failed to activate theme scripting: $e');
      // 继续执行，让主题至少可以以非脚本模式运行
    }

    try {
      await ref
          .read(themeRepositoryProvider)
          .writeActive(id: target.id, bundle: _bundleFor(target));
      state = state.copyWith(isTransitioning: false);
    } on Object catch (e) {
      state = state.copyWith(isTransitioning: false, error: '主题保存失败:$e');
    }
  }

  // 在 dispose 方法中添加（如果没有 dispose，就创建一个）
  void dispose() {
    _scriptManager?.dispose();
    super.dispose();
  }
}
