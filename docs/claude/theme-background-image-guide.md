# 主题背景图片功能说明

## 概述

NoraMusic 主题系统现已支持自定义背景图片功能。主题可以指定背景图片、不透明度和模糊效果，为应用提供更丰富的视觉体验。

## 功能特性

### 1. 背景图片支持

主题可以通过以下方式指定背景图片：

- **网络图片** - 使用 HTTP/HTTPS URL
- **本地资源** - 使用 assets 路径（需要在主题包中预先配置）
- **Base64 图片** - 未来支持（预留）

### 2. 可调节参数

- **backgroundImage** - 图片 URL 或路径
- **backgroundImageOpacity** - 不透明度（0.0 - 1.0），默认 0.3
- **backgroundImageBlur** - 模糊程度（0.0 - 20.0），默认 0.0

### 3. 渲染层次

背景渲染的层次结构（从底到顶）：

1. 纯色底层（canvas 颜色）
2. 径向渐变层
3. **背景图片层**（新增）
4. 氛围光斑层（可选）
5. 内容层

## 主题包配置

### 基本示例

```json
{
  "schemaVersion": 1,
  "id": "my-theme",
  "name": "My Theme",
  "brightness": "light",
  "backgroundImage": "https://images.unsplash.com/photo-xxx?w=1200",
  "backgroundImageOpacity": 0.2,
  "backgroundImageBlur": 2.0,
  "colors": {
    "canvas": "#FFFFFF",
    ...
  }
}
```

### 参数详解

#### backgroundImage（可选）

指定背景图片的 URL 或路径。

**网络图片示例：**
```json
"backgroundImage": "https://images.unsplash.com/photo-1522383225653-ed111181a951?w=1200&q=80"
```

**本地资源示例：**
```json
"backgroundImage": "assets/themes/my-theme/background.jpg"
```

**不使用背景图片：**
```json
// 完全省略 backgroundImage 字段
```

#### backgroundImageOpacity（可选）

背景图片的不透明度，取值范围 0.0 - 1.0：

- `0.0` - 完全透明（不可见）
- `0.1 - 0.3` - 推荐范围，既有氛围感又不影响内容阅读
- `0.5` - 半透明
- `1.0` - 完全不透明

**默认值：** `0.3`

**示例：**
```json
"backgroundImageOpacity": 0.15  // 非常淡的背景
"backgroundImageOpacity": 0.25  // 适中的背景
"backgroundImageOpacity": 0.4   // 明显的背景
```

#### backgroundImageBlur（可选）

背景图片的模糊程度，取值范围 0.0 - 20.0：

- `0.0` - 不模糊（清晰）
- `1.0 - 3.0` - 轻微模糊，推荐范围
- `5.0 - 10.0` - 中度模糊
- `10.0+` - 高度模糊

**默认值：** `0.0`

**示例：**
```json
"backgroundImageBlur": 0.0   // 清晰背景
"backgroundImageBlur": 2.0   // 轻微模糊，保留细节
"backgroundImageBlur": 5.0   // 明显模糊，更柔和
```

## 设计建议

### 1. 选择合适的图片

**推荐：**
- 低对比度的图片（避免干扰内容阅读）
- 柔和的色调（与主题颜色协调）
- 抽象或模糊的图案
- 自然风景、纹理

**避免：**
- 高对比度的图片
- 过于复杂的图案
- 包含明显文字的图片
- 色彩过于鲜艳的图片

### 2. 调节参数组合

**方案 A - 清晰背景 + 低不透明度：**
```json
"backgroundImageOpacity": 0.15,
"backgroundImageBlur": 0.0
```
适用于：简约风格、摄影作品

**方案 B - 模糊背景 + 中等不透明度：**
```json
"backgroundImageOpacity": 0.25,
"backgroundImageBlur": 3.0
```
适用于：柔和风格、艺术氛围（推荐）

**方案 C - 高度模糊 + 较高不透明度：**
```json
"backgroundImageOpacity": 0.4,
"backgroundImageBlur": 8.0
```
适用于：抽象风格、强烈氛围

### 3. 与主题颜色协调

背景图片应与主题的主色调协调：

- **粉色主题** → 樱花、花卉类图片
- **蓝色主题** → 海洋、天空类图片
- **绿色主题** → 森林、植物类图片
- **橙色主题** → 日落、暖色调图片

## 内置示例主题

主题商店中包含以下带背景图片的示例主题：

### Cherry Blossom（樱花飘落）
```json
{
  "backgroundImage": "https://images.unsplash.com/photo-1522383225653-ed111181a951?w=1200&q=80",
  "backgroundImageOpacity": 0.15,
  "backgroundImageBlur": 3.0
}
```
- 樱花背景图片
- 低不透明度 + 轻微模糊
- 营造春日浪漫氛围

### Golden Hour（黄金时刻）
```json
{
  "backgroundImage": "https://images.unsplash.com/photo-1495567720989-cebdbdd97913?w=1200&q=80",
  "backgroundImageOpacity": 0.2,
  "backgroundImageBlur": 2.0
}
```
- 日落景观图片
- 适中不透明度 + 轻微模糊
- 营造温暖氛围

### Starry Night（星空之夜）
```json
{
  "backgroundImage": "https://images.unsplash.com/photo-1419242902214-272b3f66ee7a?w=1200&q=80",
  "backgroundImageOpacity": 0.25,
  "backgroundImageBlur": 1.5
}
```
- 星空背景图片
- 适中不透明度 + 极轻模糊
- 营造神秘艺术氛围

## 性能考虑

### 图片大小

推荐使用优化后的图片：

- **分辨率**：1200-1920px 宽度足够
- **格式**：JPEG（更小）或 WebP
- **质量**：60-80% 即可（会应用模糊和不透明度）
- **文件大小**：< 500KB

### 加载处理

- 网络图片会异步加载，加载期间显示纯色背景
- 加载失败会优雅降级到纯色背景
- 不会影响应用启动速度

### 缓存

- 网络图片会被 Flutter 自动缓存
- 不需要每次都重新下载

## 技术实现

### Token 定义

在 `NoraThemeTokens` 中添加了三个新字段：

```dart
class NoraThemeTokens extends ThemeExtension<NoraThemeTokens> {
  // ...
  final String? backgroundImage;
  final double backgroundImageOpacity;
  final double backgroundImageBlur;
}
```

### 背景渲染

在 `NoraPageBackdrop` 组件中实现：

```dart
// 背景图片层
if (tokens.backgroundImage != null)
  _BackgroundImage(
    imageUrl: tokens.backgroundImage!,
    opacity: tokens.backgroundImageOpacity,
    blur: tokens.backgroundImageBlur,
  ),
```

## 常见问题

### Q: 如何移除主题的背景图片？

A: 在主题 JSON 中完全省略 `backgroundImage` 字段，或者将其设置为 `null`。

### Q: 背景图片会影响性能吗？

A: 影响很小。图片会被缓存，模糊效果使用 GPU 加速，不透明度叠加性能开销可忽略。

### Q: 可以使用本地图片作为背景吗？

A: 可以，但需要将图片添加到 assets 中，并在 pubspec.yaml 中声明。对于第三方主题包，更推荐使用网络图片。

### Q: 背景图片在深色模式下如何表现？

A: 当前版本只支持浅色主题。深色主题支持将在后续版本中添加。

### Q: 图片加载失败怎么办？

A: 会优雅降级到纯色渐变背景，不影响应用使用。

### Q: 可以使用动图或视频作为背景吗？

A: 当前版本不支持。考虑到性能和体验，只支持静态图片。

## 最佳实践

1. **测试多种设备** - 在不同屏幕尺寸上测试效果
2. **保持适中** - 不透明度 0.15-0.3 是最佳范围
3. **适度模糊** - 1-3 像素的模糊效果最自然
4. **颜色协调** - 图片色调应与主题颜色一致
5. **优化图片** - 使用压缩过的图片减少加载时间
6. **提供预览** - 在主题商店中展示背景效果

## 示例主题完整配置

```json
{
  "schemaVersion": 1,
  "id": "spring-garden",
  "name": "Spring Garden",
  "description": "春日花园，生机盎然的自然主题",
  "brightness": "light",
  "backgroundImage": "https://images.unsplash.com/photo-1490750967868-88aa4486c946?w=1200&q=80",
  "backgroundImageOpacity": 0.2,
  "backgroundImageBlur": 2.5,
  "colors": {
    "canvas": "#F1F8F4",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#E8F5E9",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#1B5E20",
    "textSecondary": "#388E3C",
    "textTertiary": "#66BB6A",
    "textOnAccent": "#FFFFFF",
    "accent": "#4CAF50",
    "accentPress": "#388E3C",
    "accentSubtle": "#1A4CAF50",
    "success": "#8BC34A",
    "successSubtle": "#1A8BC34A",
    "warning": "#FFC107",
    "warningSubtle": "#1AFFC107",
    "danger": "#F44336",
    "dangerSubtle": "#1AF44336",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#4CAF50",
    "rankFirst": "#FFD700",
    "rankSecond": "#C0C0C0",
    "rankThird": "#CD7F32"
  }
}
```

---

**提示：** 在主题商店中下载带有 "背景图" 标签的主题，体验背景图片功能！
