# 主题商店访问指南

## 如何找到主题商店

### 📍 导航路径

```
应用首页 → 个人中心/设置 → 主题设置 → 进入主题商店
```

### 详细步骤

1. **打开 NoraMusic 应用**

2. **进入"个人中心"或"设置"**
   - 通常在底部导航栏最右侧
   - 或者点击右上角的设置图标

3. **找到"主题设置"选项**
   - 在设置列表中查找
   - 应该在比较靠前的位置

4. **向下滚动到"在线主题商店"部分**
   - 在"从本地安装"下方
   - 在"已安装主题"上方

5. **点击"进入主题商店"按钮**
   - 蓝色主按钮
   - 带有商店图标

### 🔍 路由信息

- **完整路由：** `/settings/theme/store`
- **路由名称：** `themeStore`
- **父路由：** `/settings/theme` (主题设置页)

## 主题商店内容

### 当前可用主题（模拟数据）

主题商店包含以下精选主题：

#### Pro 主题包（压缩包格式）
1. **宇宙奇观 Pro** - 深空宇宙主题，多层星空背景
2. **水墨山水 Pro** - 中国风水墨画主题
3. **樱花之梦 Pro** - 日式樱花主题

#### JSON 主题
1. **午夜蓝调** - 深蓝色调主题
2. **森林绿意** - 自然绿色主题
3. **玫瑰金光** - 温暖玫瑰金主题
4. **紫罗兰梦境** - 梦幻紫色主题
5. **极光之夜** - 极光色彩主题

## 问题排查

### 问题：找不到主题商店入口

#### 可能原因 1：版本问题
主题商店是新功能，确保你使用的是最新版本。

**检查方法：**
```bash
# 查看 git commit
cd mobile
git log --oneline -5

# 应该包含：
# fe3d4c7 Add theme store, room UI overhaul and public download site
```

#### 可能原因 2：路由未正确注册
**检查代码：**
```dart
// lib/routing/app_router.dart 第 284-290 行
_page(
  'store',
  'themeStore',
  '主题商店',
  '/settings/theme',
  builder: (_, _) => const ThemeStorePage(),
),
```

#### 可能原因 3：设置页面显示不全
**检查方法：**
- 打开主题设置页面
- 确认是否能看到以下部分：
  - ✅ 当前主题
  - ✅ 从本地安装
  - ✅ 在线主题商店 ← 应该在这里
  - ✅ 已安装主题
  - ✅ 外观选项

#### 可能原因 4：按钮被隐藏或样式问题
**检查代码：**
```dart
// lib/features/settings/presentation/theme_about_pages.dart 第 100-105 行
NoraPrimaryButton(
  onPressed: () => context.push('/settings/theme/store'),
  icon: Icons.storefront_outlined,
  label: '进入主题商店',
  fullWidth: true,
),
```

### 问题：主题商店打开后是空的

#### 可能原因：数据未加载
**检查：**
1. 打开开发者工具控制台
2. 查看是否有错误日志
3. 检查 `ThemeStoreController` 是否正常初始化

**手动测试：**
```dart
// 在 theme_store_page.dart 中添加调试日志
@override
void initState() {
  super.initState();
  print('🏪 ThemeStorePage initialized');
  
  // 手动触发加载
  WidgetsBinding.instance.addPostFrameCallback((_) {
    ref.read(themeStoreControllerProvider.notifier).refresh();
  });
}
```

### 问题：点击"进入主题商店"无反应

#### 检查 1：路由是否正确
```dart
// 在 theme_about_pages.dart 中添加调试
NoraPrimaryButton(
  onPressed: () {
    print('🔗 Navigating to theme store...');
    context.push('/settings/theme/store');
  },
  icon: Icons.storefront_outlined,
  label: '进入主题商店',
  fullWidth: true,
),
```

#### 检查 2：GoRouter 是否正常
```bash
# 运行应用并查看日志
flutter run --verbose | grep -i "route"
```

## 快速验证脚本

在终端运行以下命令检查文件是否存在：

```bash
# 检查主题商店相关文件
cd /Users/zhayinggang/Documents/github-mynora-dot/NoraMusic/mobile

# 主题商店页面
ls -la lib/features/theme_store/presentation/theme_store_page.dart

# 主题商店控制器
ls -la lib/features/theme_store/application/theme_store_controller.dart

# 主题商店数据源
ls -la lib/features/theme_store/data/theme_store_repository.dart

# 路由配置
grep -n "ThemeStorePage" lib/routing/app_router.dart

# 设置页面入口
grep -n "进入主题商店" lib/features/settings/presentation/theme_about_pages.dart
```

**预期输出：**
```
✅ lib/features/theme_store/presentation/theme_store_page.dart 存在
✅ lib/features/theme_store/application/theme_store_controller.dart 存在
✅ lib/features/theme_store/data/theme_store_repository.dart 存在
✅ 路由已注册（第 289 行）
✅ 入口按钮已配置（第 100-105 行）
```

## 直接测试主题商店

如果通过正常导航找不到，可以使用代码直接打开：

### 方法 1：修改初始路由
```dart
// lib/app/app.dart
GoRouter.create(
  initialLocation: '/settings/theme/store',  // 直接打开主题商店
)
```

### 方法 2：添加测试按钮
在任意页面添加测试按钮：

```dart
FloatingActionButton(
  onPressed: () => context.push('/settings/theme/store'),
  child: Icon(Icons.storefront),
)
```

### 方法 3：使用 Flutter DevTools
1. 打开 Flutter DevTools
2. 在 Widget Inspector 中搜索 `ThemeStorePage`
3. 查看是否能找到该 Widget

## 重新安装后的检查清单

如果你重新安装了应用：

- [ ] 确认使用的是包含主题商店的分支/commit
- [ ] 运行 `flutter clean && flutter pub get`
- [ ] 检查是否有编译错误
- [ ] 确认路由配置文件未被覆盖
- [ ] 查看应用日志中是否有错误
- [ ] 尝试热重启（不是热重载）

## 联系信息

如果以上方法都无法解决问题，请提供：
1. 应用版本/Git commit hash
2. 控制台错误日志
3. 导航路径截图
4. 设置页面截图

---

**最后更新：** 2024
**相关文档：**
- `docs/theme-system-ultimate-architecture.md` - 主题系统架构
- `docs/claude/phase2-testing-guide.md` - Phase 2 测试指南
