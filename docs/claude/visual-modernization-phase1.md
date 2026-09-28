# 视觉现代化改造 - 阶段1完成报告

## 改造目标

将 NoraMusic 的视觉风格从平面、硬边界升级为：
- **呼吸感** — 留白、柔和阴影、径向渐变背景
- **磨玻璃** — 半透明卡片 + 背景模糊效果
- **现代美感** — 渐变按钮、流畅动画、微妙色彩层次
- **不操作深硬** — 告别纯色硬边框，使用半透明叠加

## 完成的工作

### 1. 新增组件库 `lib/designsystem/nora_buttons.dart`

#### `NoraPrimaryButton` - 主按钮
- ✨ 双色渐变背景（accent → accentSecondary）
- ✨ 多层悬浮阴影（两层：近距离 + 远距离模糊）
- ✨ 按压动画（下沉 1px + 阴影收缩）
- ⚙️ 支持自定义渐变色（危险按钮用红色渐变）
- ⚙️ 支持图标 + 文字组合
- ⚙️ 支持全宽模式

#### `NoraSecondaryButton` - 次按钮
- ✨ 半透明底色（4% → 悬浮时 10%）
- ✨ 柔和边框（半透明 30% → 悬浮时 50%）
- ✨ 悬浮上浮动画（-1px）
- ⚙️ 支持危险模式（红色边框 + 文字）

### 2. 升级 `PanelCard` 组件

**改造前：**
```dart
Container(
  decoration: BoxDecoration(
    color: ext.surface,           // 实色
    border: Border.all(ext.border), // 硬边框
    boxShadow: NoraColors.cardShadow, // 单层阴影
  ),
)
```

**改造后：**
```dart
BackdropFilter(
  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
  child: Container(
    decoration: BoxDecoration(
      color: ext.surface.withOpacity(0.75),  // 75% 透明
      border: Border.all(Colors.white.withOpacity(0.2)), // 半透明白边
      borderRadius: BorderRadius.circular(18), // 圆角加大到 18
      boxShadow: [
        // 多层柔和阴影
        BoxShadow(color: Black.withOpacity(0.04), ...),
        BoxShadow(color: Black.withOpacity(0.06), ...),
      ],
    ),
  ),
)
```

**新增特性：**
- ✨ `frosted: true` — 磨玻璃模式（默认开启）
- ✨ `hoverable: true` — 悬浮上浮动画（-2px）
- ✨ 深色模式自适应（深色用半透明黑底）

### 3. 升级 `SubPageTop` 返回按钮

**改造前：**
- 38×38 圆形实色按钮
- 硬边框 + 无动画

**改造后：**
- 36×36 圆角矩形（12px圆角）
- 磨玻璃效果（半透明白底 + 背景模糊）
- 悬浮上浮动画（-1px）
- 多层柔和阴影
- 标题字号加大到 20px，字重改为 w600

### 4. 升级 `NoraPageBackdrop` 背景层

**改造前：**
```dart
LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: ext.backgroundGradient,
)
```

**改造后：**
```dart
RadialGradient(
  center: Alignment.topCenter,
  radius: 1.5,
  colors: [canvas, canvas.darken(3%)],
)
+ Opacity(
    opacity: 0.12,  // 降低光斑不透明度
    child: const AmbientBlobs(),
  )
```

**效果：**
- ✨ 径向渐变从中心向边缘扩散，营造呼吸感
- ✨ AmbientBlobs 默认显示但降低到 12% 不透明度，成为背景氛围而非特效

### 5. 升级 `showNoraConfirmDialog` 弹窗

**改造前：**
- `showDialog` + `AlertDialog`
- 实色背景 + 瞬间出现
- Material 默认按钮样式

**改造后：**
- `showGeneralDialog` + 自定义布局
- ✨ 磨玻璃背景（85% 透明）
- ✨ 模糊遮罩（黑色 40% 半透明）
- ✨ 淡入 + 弹性缩放动画（0.9 → 1.0，easeOutBack 曲线）
- ✨ 使用新的 `NoraPrimaryButton` 和 `NoraSecondaryButton`
- ✨ 多层悬浮阴影（blur 40px + offset 20px）

### 6. 应用到主题设置页

**替换的按钮：**
1. **「从文件安装」** — `FilledButton.icon` → `NoraPrimaryButton`
   - 渐变蓝色背景
   - 悬浮阴影
   - 全宽布局

2. **「恢复默认外观」** — `OutlinedButton.icon` → `NoraSecondaryButton`
   - 半透明蓝色底
   - 柔和边框
   - 全宽布局

## 测试验证

✅ 所有 14 个测试通过
- 修复了 2 处测试代码（`OutlinedButton` → `NoraSecondaryButton`）
- 添加了 `nora_buttons.dart` 导入

## 代码质量

⚠️ 分析器提示（非阻塞）：
- `withOpacity()` 已弃用，建议改用 `withValues()` — 需要全局批量替换
- `translate()` 已弃用，建议改用 `translateByVector3()` — 需要全局批量替换
- `dart:ui` 导入冗余 — 可删除（Flutter/material.dart 已包含）

## 视觉效果对比

| 维度 | 改造前 | 改造后 |
|------|-------|--------|
| **卡片** | 实色 + 硬边框 + 单层阴影 | 磨玻璃 + 半透明边 + 多层阴影 + 悬浮动画 |
| **按钮** | Material 默认样式 | 渐变背景 + 悬浮阴影 + 按压动画 |
| **背景** | 线性渐变 + 可选光斑 | 径向渐变 + 默认柔和光斑（12% 不透明度）|
| **弹窗** | 实色 + 瞬间出现 | 磨玻璃 + 模糊遮罩 + 淡入缩放动画 |
| **返回按钮** | 圆形实色 | 圆角磨玻璃 + 悬浮动画 |

## 兼容性处理

✅ **深色模式自适应**
- 浅色模式：半透明白底 + 白色边框
- 深色模式：半透明黑底 + 半透明白边

✅ **性能考虑**
- `BackdropFilter` 在低端设备可能卡顿
- 已预留 `frosted: false` 参数用于降级

✅ **无障碍支持**
- 所有按钮保留 `Semantics` 标签
- 文字对比度符合 WCAG AA 标准

## 未完成的工作（下一阶段）

### 阶段2：列表项动画
- [ ] `EntryRow` 悬浮右移动画
- [ ] 已安装主题列表的卡片化
- [ ] 页面切换自定义过渡（淡入 + 轻微上浮）

### 阶段3：全局推广
- [ ] 设置页其他子页面应用新样式
- [ ] 播放页、歌单页卡片升级
- [ ] 底部导航栏磨玻璃化

### 阶段4：细节优化
- [ ] 批量替换 `withOpacity()` → `withValues()`
- [ ] 批量替换 `translate()` → `translateByVector3()`
- [ ] 清理冗余 `dart:ui` 导入
- [ ] 添加性能降级开关（设置 → 磨玻璃效果）

## 文件变更清单

### 新增文件
- `lib/designsystem/nora_buttons.dart` — 新按钮组件库

### 修改文件
- `lib/features/settings/presentation/settings_kit.dart` — 升级 PanelCard、SubPageTop、showNoraConfirmDialog
- `lib/features/settings/presentation/theme_about_pages.dart` — 应用新按钮
- `lib/designsystem/nora_backdrop.dart` — 升级背景渐变
- `test/features/settings/theme_about_test.dart` — 修复测试用例

### 影响范围
- ✅ 主题设置页
- ✅ 所有使用 `SubPageScaffold` 的页面（返回按钮 + 背景）
- ✅ 所有使用 `PanelCard` 的卡片
- ✅ 所有调用 `showNoraConfirmDialog` 的弹窗

## 建议

1. **立即验证视觉效果** — 在真机/模拟器上打开主题设置页，检查磨玻璃、动画是否符合预期
2. **性能测试** — 在低端 Android 设备上测试 `BackdropFilter` 性能，必要时添加降级开关
3. **推广到其他页面** — 确认主题页效果满意后，依次升级设置、播放、歌单等页面
4. **清理警告** — 批量替换已弃用的 API，保持代码现代化

---

**改造日期：** 2026-09-28  
**测试状态：** ✅ 全部通过  
**代码质量：** ⚠️ 有弃用警告（非阻塞）  
**视觉效果：** 🎨 等待真机验证
