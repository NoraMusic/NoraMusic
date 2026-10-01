# ThemeController 集成脚本化主题 - 实施指南

## 📋 集成步骤

### 1. 修改 ThemeController 添加脚本管理器

在 `theme_controller.dart` 中添加：

```dart
import 'scripted_theme_manager.dart';

class ThemeController extends Notifier<ThemeState> {
  // 添加脚本管理器
  ScriptedThemeManager? _scriptManager;
  
  @override
  ThemeState build() {
    // 初始化脚本管理器
    _scriptManager = ref.read(scriptedThemeManagerProvider);
    
    final repository = ref.read(themeRepositoryProvider);
    final installed = _loadInstalled(repository);
    final active = _restoreActive(repository, installed);
    
    // 激活主题脚本（异步，不阻塞）
    Future.microtask(() => _scriptManager?.activateTheme(active));
    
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
    await _scriptManager?.activateTheme(target);
    
    try {
      await ref
          .read(themeRepositoryProvider)
          .writeActive(id: target.id, bundle: _bundleFor(target));
      state = state.copyWith(isTransitioning: false);
    } on Object catch (e) {
      state = state.copyWith(isTransitioning: false, error: '主题保存失败:$e');
    }
  }
  
  @override
  void dispose() {
    _scriptManager?.dispose();
    super.dispose();
  }
}
```

### 2. 集成播放状态事件

在播放器相关代码中添加事件通知。找到播放状态变化的地方：

```dart
// 在 PlaybackService 或相关服务中
void _onPlaybackStateChanged(PlaybackState state) {
  // 原有逻辑
  // ...
  
  // 通知主题脚本
  final scriptManager = ref.read(scriptedThemeManagerProvider);
  scriptManager.notifyPlayStateChange(state);
}

void _onTrackChanged(Track track) {
  // 原有逻辑
  // ...
  
  // 通知主题脚本
  final scriptManager = ref.read(scriptedThemeManagerProvider);
  scriptManager.notifyTrackChange(track);
}
```

### 3. 添加帧更新循环

创建一个全局的更新循环来驱动主题脚本的 `onUpdate` 钩子：

```dart
// 在 app.dart 或主入口
class _AppState extends State<App> with SingleTickerProviderStateMixin {
  late AnimationController _updateController;
  DateTime _lastUpdateTime = DateTime.now();
  
  @override
  void initState() {
    super.initState();
    
    // 创建更新循环
    _updateController = AnimationController(
      vsync: this,
      duration: const Duration(days: 365),
    )..repeat();
    
    _updateController.addListener(_onUpdate);
  }
  
  void _onUpdate() {
    final now = DateTime.now();
    final dt = now.difference(_lastUpdateTime).inMilliseconds / 1000.0;
    _lastUpdateTime = now;
    
    // 通知脚本管理器
    final container = ProviderScope.containerOf(context, listen: false);
    final scriptManager = container.read(scriptedThemeManagerProvider);
    scriptManager.update(dt);
  }
  
  @override
  void dispose() {
    _updateController.dispose();
    super.dispose();
  }
}
```

### 4. 处理主题包目录

修改 `ScriptedThemeManager.activateTheme` 获取实际的主题包目录：

```dart
Future<void> activateTheme(AppTheme theme) async {
  await deactivateCurrentTheme();

  if (theme.source == AppThemeSource.builtin) {
    return;
  }

  try {
    // 从主题包管理器获取目录
    final packageManager = ref.read(themePackageManagerProvider);
    final themeDirectory = packageManager.getThemeDirectory(theme.id);
    
    if (themeDirectory == null) {
      debugPrint('⚠️ Theme directory not found for ${theme.id}');
      return;
    }

    final context = ThemeContextFactory.create(
      themeDirectory: themeDirectory,
      themeId: theme.id,
      themeVersion: theme.version ?? '1.0.0',
      ref: ref,
    );

    final lifecycle = ThemeLifecycle(context: context);

    // 检查是否有 Lua 脚本
    final scriptPath = '$themeDirectory/scripts/main.lua';
    final scriptFile = File(scriptPath);
    
    LuaThemeRuntime? luaRuntime;
    if (await scriptFile.exists()) {
      luaRuntime = LuaThemeRuntime(
        context: context,
        lifecycle: lifecycle,
      );
      await luaRuntime.init(scriptPath);
      debugPrint('✅ Lua runtime initialized for theme ${theme.id}');
    } else {
      debugPrint('ℹ️ No Lua script found for theme ${theme.id}');
    }

    _currentState = ScriptedThemeState(
      themeId: theme.id,
      context: context,
      lifecycle: lifecycle,
      luaRuntime: luaRuntime,
    );

    await lifecycle.initialize();
    debugPrint('🎨 Theme ${theme.id} scripting activated');
  } catch (e, stackTrace) {
    debugPrint('❌ Failed to activate theme scripting: $e');
    debugPrint('Stack trace: $stackTrace');
  }
}
```

---

## 🔧 需要的代码修改

### 文件清单

1. **theme_controller.dart** - 添加脚本管理器集成
2. **app.dart** - 添加帧更新循环
3. **audio_playback_service.dart** - 添加事件通知
4. **scripted_theme_manager.dart** - 完善主题包目录获取

### 依赖关系

```
ThemeController
    ↓
ScriptedThemeManager
    ↓
ThemeContext + ThemeLifecycle + LuaThemeRuntime
    ↓
PlaybackStateProvider + AudioDataProvider + SystemInfoProvider
```

---

## ✅ 测试步骤

### 1. 加载测试主题
```dart
// 在设置页或主题商店中
final controller = ref.read(themeControllerProvider.notifier);
await controller.activate('lua-test-theme');
```

### 2. 验证日志输出
应该看到：
```
🎨 Lua theme loaded!
📱 Screen: 375.0x812.0
🌓 Dark mode: false
✅ Lua runtime initialized for theme lua-test-theme
🎨 Theme lua-test-theme scripting activated
```

### 3. 播放音乐验证
播放音乐时应该看到：
```
🎵 Track changed:
   Name: Song Name
   Artist: Artist Name
▶️  Playing
🎵 Song Name - Artist Name | Bass: 0.45, Mid: 0.32, Treble: 0.28
💓 Beat detected! Intensity: 0.65
```

### 4. 切换主题验证
切换到另一个主题时应该看到：
```
👋 Lua theme disposed
👋 Theme lua-test-theme scripting deactivated
```

---

## 🐛 常见问题

### 问题 1: 找不到主题包目录
**症状**: `Theme directory not found`

**解决**:
- 检查主题包是否正确安装
- 检查 `ThemePackageManager.getThemeDirectory` 是否正确实现
- 确认主题包已解压

### 问题 2: Lua 脚本加载失败
**症状**: `Failed to load Lua script`

**解决**:
- 检查 `scripts/main.lua` 文件是否存在
- 检查 Lua 脚本语法是否正确
- 查看完整的错误信息和堆栈跟踪

### 问题 3: API 调用返回空值
**症状**: Lua 中 `context.playback.currentTrack()` 返回 nil

**解决**:
- 检查 `PlaybackStateProviderImpl` 是否正确连接到播放服务
- 确认当前有音乐正在播放
- 检查 MediaItem 是否正确转换为 Track

### 问题 4: 钩子不触发
**症状**: `onUpdate` 或 `onTrackChange` 不被调用

**解决**:
- 检查帧更新循环是否正常运行
- 检查播放状态事件是否正确发送
- 确认 ThemeLifecycle 已正确初始化

---

## 📊 性能监控

### 添加性能日志

```dart
void update(double dt) {
  if (_currentState == null) return;
  
  final start = DateTime.now();
  _currentState!.lifecycle.update(dt);
  final elapsed = DateTime.now().difference(start);
  
  // 警告：脚本执行超过 5ms
  if (elapsed.inMilliseconds > 5) {
    debugPrint('⚠️ Theme script update took ${elapsed.inMilliseconds}ms');
  }
}
```

### 监控指标
- 脚本执行时间（目标 < 5ms）
- 内存使用（目标 < 10MB）
- FPS 影响（目标 ≥ 55fps）

---

## 🎉 完成标志

集成成功的标志：
- ✅ 可以加载带 Lua 脚本的主题
- ✅ Lua API 调用正常工作
- ✅ 生命周期钩子正确触发
- ✅ 播放状态变化可以被脚本感知
- ✅ 主题切换时正确清理资源
- ✅ 性能无明显影响（FPS ≥ 55）

---

## 📝 下一步

集成完成后：
1. 创建完整的端到端测试
2. 编写 API 使用文档
3. 创建更多示例主题
4. 性能优化和压力测试
5. 准备 Phase 2 完成报告
