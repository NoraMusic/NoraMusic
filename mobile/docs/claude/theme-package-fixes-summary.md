# 主题包问题修复总结

## 已完成的修复

### 1. Pro 主题下载安装错误 ✅
**问题**: 点击下载按钮提示"主题包不存在"
**修复**: 
- 修改 `theme_store_repository.dart`，从 assets 加载 Pro 主题包文件
- 修改 `theme_store_controller.dart`，处理文件路径和 JSON 两种格式
- 添加 `_PackagedTheme` 类实现 `AppTheme` 接口
- 使用 `jsonEncode` 正确序列化主题 tokens

### 2. 水墨山水 Pro 播放器呼吸效果过强 ✅
**修复**: 
- `breathDuration`: 6000ms → 8000ms（减慢速度）
- `breathScale`: 0.02 → 0.008（减小幅度 60%）

### 3. 宇宙奇观 Pro 配色优化 ✅
**修复**: 
- Primary: `#6366F1` → `#4A90E2`（更柔和的天空蓝）
- Secondary: `#8B5CF6` → `#7B68EE`（中紫罗兰）
- Accent: `#EC4899` → `#FFB6C1`（浅粉色）
- Background/Surface: 提升亮度，改善对比度
- Text colors: 优化可读性

### 4. 添加字体配置 ✅
**修复**: 水墨山水 Pro 的 `theme.json` 中添加了 `body` 字体配置，确保全局应用

## 待解决的问题

### 问题 1: 字体在应用重启后失效 🔴

**原因分析**:
- `FontLoader` 加载的字体只存在于当前应用会话的内存中
- 应用退出后，动态加载的字体会被清理
- 主题包中的字体文件路径未持久化

**解决方案**:
需要在主题激活时将字体持久化到应用目录，并在应用启动时重新加载：

```dart
// 在 theme_loader.dart 的 _loadCustomFonts 方法中
static Future<void> _loadCustomFonts(
  Directory themeDir,
  Map<String, FontAsset> fonts,
) async {
  // 1. 将字体文件复制到持久化目录
  final appDir = await getApplicationDocumentsDirectory();
  final fontsDir = Directory('${appDir.path}/theme_fonts');
  await fontsDir.create(recursive: true);
  
  for (final entry in fonts.entries) {
    final fontAsset = entry.value;
    final fontPath = ThemePackageLoader.resolveAssetPath(themeDir, fontAsset.path);
    final fontFile = File(fontPath);
    
    if (await fontFile.exists()) {
      // 复制到持久化目录
      final fontFamily = fontAsset.family ?? entry.key;
      final persistentFontFile = File('${fontsDir.path}/$fontFamily.ttf');
      await fontFile.copy(persistentFontFile.path);
      
      // 加载字体
      final fontBytes = await persistentFontFile.readAsBytes();
      final fontLoader = FontLoader(fontFamily);
      fontLoader.addFont(Future.value(fontBytes.buffer.asByteData()));
      await fontLoader.load();
      
      // 保存字体路径到配置
      await _saveFontConfig(fontFamily, persistentFontFile.path);
    }
  }
}
```

### 问题 2: 主题商店首次进入提示"加载失败或暂无内容" 🟡

**原因分析**:
- `ThemeStoreController` 在 `build()` 中异步调用 `_loadThemes()`
- UI 在数据加载完成前就渲染了，此时 `themes` 为空数组
- 显示逻辑: `if (!isLoading && themes.isEmpty)` → 显示空状态

**解决方案 A** - 修改初始状态:
```dart
@override
ThemeStoreState build() {
  // 初始状态设为加载中
  Future.microtask(() => _loadThemes());
  return const ThemeStoreState(isLoading: true);  // 添加 isLoading: true
}
```

**解决方案 B** - 在页面层处理:
```dart
// 在 theme_store_page.dart 中
@override
void initState() {
  super.initState();
  // 确保数据已加载
  Future.microtask(() {
    ref.read(themeStoreControllerProvider.notifier).refresh();
  });
}
```

### 问题 3: 背景图片替换 🟡

**当前状态**: 主题配置已更新，等待新背景图

**操作步骤**:
1. 将水墨山水图保存为 `temp_themes/new-ink-wash-bg.jpg`
2. 将宇宙星系图保存为 `temp_themes/new-cosmic-bg.jpg`
3. 运行脚本:
```bash
cd temp_themes
chmod +x replace_backgrounds.sh
./replace_backgrounds.sh
```

## 文件更改清单

- ✅ `lib/features/theme_store/data/theme_store_repository.dart`
- ✅ `lib/features/theme_store/application/theme_store_controller.dart`
- ✅ `assets/themes/ink-wash-mountains-pro.noratheme`
- ✅ `assets/themes/cosmic-universe-pro.noratheme`
- 🔴 `lib/theme/theme_loader.dart` (待修复字体持久化)
- 🟡 `lib/features/theme_store/application/theme_store_controller.dart` (待修复初始加载)

## 测试检查项

- [x] Pro 主题可以下载
- [x] 水墨山水 Pro 呼吸效果减弱
- [x] 宇宙奇观 Pro 配色改善
- [ ] 字体在重启后仍然生效
- [ ] 主题商店首次进入正常显示
- [ ] 新背景图正确显示
