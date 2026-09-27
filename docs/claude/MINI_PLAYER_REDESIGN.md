# 迷你播放器重新设计报告

## 🎨 设计概览

完全重新设计了迷你播放器，提供更丰富的控制功能和更好的交互体验。

---

## ✅ 已实现的功能

### 1. **可拖动的进度条**
**之前**: 1px不可交互的细线进度指示器  
**现在**: 完整的可拖动进度条

**特性**:
- 高度 20px 的交互区域
- 拖动时从 3px 加粗到 4px
- 渐变进度轨道 (accent → accentSecondary)
- 拖动时显示白色圆形指示器 (12x12px)
- 指示器带渐变色光晕 (alpha: 0.5, blurRadius: 8)
- 触觉反馈: lightImpact 开始，mediumImpact 结束
- 支持点击快速定位和拖动调节

**代码位置**: `global_player_bar.dart:91-181`

---

### 2. **圆形转动封面**
**之前**: 方形封面旋转  
**现在**: 圆形封面旋转

**实现**:
```dart
RotationTransition(
  turns: _rotationController,
  child: ClipOval(
    child: CoverImage(
      size: 48,
      // ...
    ),
  ),
)
```

- 使用 `ClipOval` 裁剪为正圆形
- 尺寸: 48x48px
- 播放时 20秒匀速旋转
- 暂停时停止旋转

**代码位置**: `global_player_bar.dart:219-230`

---

### 3. **完整的控制按钮组**
新增 5 个控制按钮，从左到右：

#### **上一首按钮**
- 尺寸: 36x36px 圆形
- 背景: `surfaceVariant` (alpha: 0.5)
- 图标: `Icons.skip_previous` (20px)
- 当前功能: 跳转到歌曲开头
- TODO: 实现完整的上一首逻辑

#### **播放/暂停按钮** (主按钮)
- 尺寸: 40x40px 圆形
- 渐变背景: accent → accentSecondary
- 白色图标 (22px)
- 渐变阴影效果
- 加载时显示 CircularProgressIndicator

#### **下一首按钮**
- 尺寸: 36x36px 圆形
- 背景: `surfaceVariant` (alpha: 0.5)
- 图标: `Icons.skip_next` (20px)
- 功能: 切换到下一首歌曲

#### **收藏按钮**
- 尺寸: 36x36px 圆形
- 背景: `surfaceVariant` (alpha: 0.5)
- 图标: `Icons.favorite_border` (18px)
- TODO: 实现收藏/取消收藏逻辑

#### **队列按钮**
- 尺寸: 36x36px 圆形
- 背景: `surfaceVariant` (alpha: 0.5)
- 图标: `Icons.queue_music` (18px)
- 功能: 导航到 `/queue` 页面

**代码位置**: `global_player_bar.dart:250-368`

---

## 📐 布局结构

```
┌─────────────────────────────────────────────────┐
│ ████████████████▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░░░░░░░   │ ← 可拖动进度条 (20px)
├─────────────────────────────────────────────────┤
│                                                 │
│  ⭕   歌曲名                  ⏮ ▶️ ⏭ ❤️ 📋    │
│  48px  艺术家名              控制按钮组         │
│  圆形                                           │
│                                                 │
└─────────────────────────────────────────────────┘
```

### 尺寸说明
- **总高度**: 约 88px (20px进度条 + 8px间距 + 56px内容 + 4px底部间距)
- **封面**: 48x48px 圆形
- **主按钮**: 40x40px (播放/暂停)
- **副按钮**: 36x36px (上一首、下一首、收藏、队列)
- **按钮间距**: 8px

---

## 🎯 交互细节

### 进度条拖动
1. **点击定位**: 
   - `onTapDown`: 立即更新进度
   - `onTapUp`: 执行 seek 操作
   
2. **拖动调节**:
   - `onHorizontalDragStart`: 进入拖动模式
   - `onHorizontalDragUpdate`: 实时更新进度显示
   - `onHorizontalDragEnd`: 执行 seek 操作

3. **视觉反馈**:
   - 拖动时轨道加粗 (3px → 4px)
   - 显示白色圆形指示器
   - 指示器位置跟随拖动进度

### 按钮交互
- 所有按钮使用 `PressableWidget` 包裹
- 按下时缩放到 0.96
- 每次点击触发 `HapticFeedback.lightImpact()`
- 无歌曲时按钮禁用，显示为灰色

### 封面旋转
- 播放时启动 20秒匀速旋转动画
- 暂停时立即停止旋转
- 使用 `AnimationController.repeat()` 实现循环

---

## 🔧 技术实现

### 状态管理
```dart
class _GlobalPlayerBarState extends State<GlobalPlayerBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;
  bool _isDragging = false;
  double? _dragProgress;
  
  // ...
}
```

- `_rotationController`: 控制封面旋转动画
- `_isDragging`: 进度条拖动状态
- `_dragProgress`: 临时拖动进度值

### 进度计算
```dart
final currentProgress = _dragProgress ??
    (totalSeconds > 0 ? (state.progress / totalSeconds).clamp(0.0, 1.0) : 0.0);
```

拖动时优先使用 `_dragProgress`，否则使用实际播放进度。

### Seek 实现
```dart
void _handleSeek(double progress) {
  final totalSeconds = catalogDuration ?? trackDuration ?? 0;
  if (totalSeconds > 0) {
    final targetSeconds = (totalSeconds * progress).toInt();
    ref.read(playerProvider.notifier).seek(Duration(seconds: targetSeconds));
  }
}
```

---

## 📝 待实现功能 (TODO)

### 1. 上一首逻辑
```dart
// 当前临时实现: 跳转到开头
ref.read(playerProvider.notifier).seek(Duration.zero);

// 理想实现:
// - 播放时间 < 3秒: 切换到上一首
// - 播放时间 >= 3秒: 跳转到开头
```

### 2. 收藏功能
```dart
// TODO: 实现收藏逻辑
// - 检查当前歌曲是否已收藏
// - 切换收藏状态
// - 更新图标: favorite_border ↔ favorite
// - 显示 Toast 提示
```

### 3. 队列页面
```dart
// 当前: context.push('/queue');
// TODO: 创建队列页面
// - 显示当前播放列表
// - 支持拖动排序
// - 支持删除歌曲
// - 显示历史播放
```

---

## 🎨 视觉效果

### 颜色方案
- **进度轨道背景**: 
  - 深色模式: `surfaceVariant`
  - 浅色模式: `Color(0x1F1A2230)`
- **进度轨道填充**: 渐变 (accent → accentSecondary)
- **拖动指示器**: 白色 + 渐变光晕
- **主按钮**: 渐变背景 + 阴影
- **副按钮**: 半透明背景 (alpha: 0.5)

### 阴影效果
- **主按钮阴影**: 
  ```dart
  BoxShadow(
    color: ext.accent.withValues(alpha: 0.35),
    blurRadius: 12,
    offset: Offset(0, 4),
  )
  ```
- **指示器光晕**:
  ```dart
  BoxShadow(
    color: ext.accent.withValues(alpha: 0.5),
    blurRadius: 8,
    spreadRadius: 2,
  )
  ```

---

## 📱 响应式设计

### 移动设备优化
- 触摸区域充足 (最小 36x36px)
- 按钮间距合理 (8px)
- 进度条交互区域 20px 高度
- 触觉反馈提升手感

### 信息优先级
1. **核心控制**: 播放/暂停按钮最大 (40px)
2. **次要控制**: 上一首/下一首 (36px)
3. **辅助功能**: 收藏/队列 (36px)
4. **信息展示**: 封面 (48px) + 歌曲信息

---

## 🔄 对比总结

| 功能 | 之前 | 现在 |
|------|------|------|
| 进度条 | 1px 不可交互 | 可拖动，带指示器 |
| 封面形状 | 方形旋转 | 圆形旋转 |
| 控制按钮 | 1个 (播放/暂停) | 5个 (完整控制) |
| 按钮尺寸 | 48x48px | 主按钮 40px，副按钮 36px |
| 交互方式 | 滑动切歌 | 按钮操作 |
| 功能数量 | 3个 (播放、切歌、打开) | 8个 (播放、上下曲、收藏、队列、拖动进度、打开) |

---

## 📊 用户体验提升

### 操作效率
- ✅ 一键访问常用功能（不需要打开全屏播放器）
- ✅ 进度条直接拖动调节
- ✅ 快速切换歌曲
- ✅ 快速收藏/查看队列

### 视觉反馈
- ✅ 圆形转动封面更清晰
- ✅ 拖动指示器实时跟随
- ✅ 按钮缩放动画
- ✅ 渐变色视觉吸引力

### 触觉反馈
- ✅ 每次交互都有震动反馈
- ✅ 区分轻重两级反馈

---

## 🧪 测试建议

### 基础功能
1. ✅ 播放/暂停切换
2. ✅ 下一首切换
3. ⚠️ 上一首（当前为跳转开头）
4. ❌ 收藏功能（待实现）
5. ⚠️ 队列页面（路由存在，页面待创建）

### 进度条交互
1. ✅ 点击快速定位
2. ✅ 拖动调节进度
3. ✅ 指示器显示
4. ✅ 触觉反馈
5. ✅ 无歌曲时禁用

### 视觉效果
1. ✅ 封面圆形裁剪
2. ✅ 播放时旋转
3. ✅ 暂停时停止
4. ✅ 按钮禁用状态
5. ✅ 渐变色显示

### 响应测试
- [ ] 荣耀80GT 真机测试
- [ ] iQOO Z9 Turbo+ 真机测试
- [ ] 不同屏幕尺寸适配
- [ ] 深色/浅色模式切换

---

**完成时间**: 2026-09-27  
**文件路径**: `mobile/lib/features/player/presentation/global_player_bar.dart`  
**代码行数**: 393 行
