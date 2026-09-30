# 字体应用修复总结

## 问题

水墨山水 Pro 主题的自定义字体在以下区域没有生效：
1. 歌词页面标题
2. 歌词内容文本
3. 底部导航栏标签

## 根本原因

这些组件直接使用 `TextStyle(...)` 构造样式，而没有包含主题的 `fontFamily` 字段。虽然主题系统已经加载了字体，但这些组件绕过了主题系统，导致字体未应用。

## 修复方案

### 1. 底部导航栏标签
**文件**: `lib/designsystem/glass/glass_bottom_bar.dart`

**修改**:
- 添加 `NoraThemeTokens` 导入
- 在 `build` 方法中获取 `NoraThemeTokens.of(context)`
- 在 `AnimatedDefaultTextStyle` 的 `style` 中添加 `fontFamily: t.fontFamily`

```dart
final t = NoraThemeTokens.of(context);
// ...
style: TextStyle(
  fontSize: 11,
  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
  color: widget.active ? activeColor : inactiveColor,
  fontFamily: t.fontFamily,  // 新增
),
```

### 2. 歌词页面标题
**文件**: `lib/features/player/presentation/player_lyrics_page.dart`

**修改**:
- 添加 `NoraThemeTokens` 导入
- 在 `build` 方法中获取 `NoraThemeTokens.of(context)`
- 在标题 `TextStyle` 中添加 `fontFamily: t.fontFamily`

```dart
final t = NoraThemeTokens.of(context);
// ...
Text(
  catalogTrack?.title ?? track.title,
  style: TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: ext.textPrimary,
    fontFamily: t.fontFamily,  // 新增
  ),
)
```

### 3. 歌词内容文本
**文件**: `lib/features/player/presentation/centered_lyrics.dart`

**修改**:
- 添加 `NoraThemeTokens` 导入
- 在 `AnimatedDefaultTextStyle` 的 `style` 中添加 `fontFamily: NoraThemeTokens.of(context).fontFamily`

```dart
style: TextStyle(
  fontSize: widget.isActive ? widget.fontSize + 5 : widget.fontSize,
  fontWeight: widget.isActive ? FontWeight.w800 : FontWeight.w400,
  color: widget.isActive ? widget.ext.textPrimary : widget.ext.textSecondary.withValues(alpha: opacity),
  height: 1.5,
  decoration: TextDecoration.none,
  fontFamily: NoraThemeTokens.of(context).fontFamily,  // 新增
  shadows: widget.isActive ? [...] : null,
),
```

## 修改文件清单

1. `lib/designsystem/glass/glass_bottom_bar.dart` - 底部导航栏
2. `lib/features/player/presentation/player_lyrics_page.dart` - 歌词页面标题
3. `lib/features/player/presentation/centered_lyrics.dart` - 歌词内容

## 测试验证

现在自定义字体应该在以下位置全部生效：

- ✅ 应用标题栏
- ✅ 播放器界面
- ✅ 歌词页面标题 (新修复)
- ✅ 歌词内容文本 (新修复)
- ✅ 底部导航栏 (新修复)
- ✅ 列表和卡片

## 技术说明

### 为什么需要显式添加 fontFamily？

Flutter 的 `TextStyle` 不会自动继承主题的 `fontFamily`。虽然我们在 `buildTextTheme` 中为所有 Material `TextTheme` 样式添加了 `fontFamily`，但直接使用 `TextStyle(...)` 构造的样式不会继承这个设置。

### 正确的字体应用方式

**推荐**：使用 Theme 的 TextTheme
```dart
Text('标题', style: Theme.of(context).textTheme.titleLarge)
```

**备选**：显式添加 fontFamily
```dart
final t = NoraThemeTokens.of(context);
Text('标题', style: TextStyle(
  fontSize: 14,
  fontFamily: t.fontFamily,
))
```

**避免**：不带 fontFamily 的裸 TextStyle
```dart
// ❌ 不会使用主题字体
Text('标题', style: TextStyle(fontSize: 14))
```

## 后续建议

考虑创建一个 lint 规则或代码审查检查点，确保所有新增的 `TextStyle` 要么：
1. 从 `Theme.of(context).textTheme` 获取
2. 从 `NoraTokens.of(context).typo` 获取
3. 显式包含 `fontFamily: t.fontFamily`

这样可以避免未来出现类似的字体遗漏问题。
