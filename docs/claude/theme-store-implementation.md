# 主题商店功能实现文档

## 概述

本次实现为 NoraMusic 添加了完整的主题系统和在线主题商店功能，包括：

1. **5 套新的内置主题**，提供多样化的视觉风格
2. **在线主题商店**，支持浏览、下载、安装和激活主题
3. **完整的主题管理**，统一的安装和卸载流程

## 一、新增内置主题

在原有 `Nora Light` 基础上，新增 5 套精心设计的主题：

### 1. Sakura Pink（樱花粉）
- **ID**: `sakura-pink`
- **特点**: 温柔粉调，浪漫而温暖
- **色彩**: 樱花粉底色 + 玫瑰金强调色
- **适用场景**: 喜欢柔和浪漫风格的用户

### 2. Purple Dream（紫梦）
- **ID**: `purple-dream`
- **特点**: 优雅紫调，艺术与梦幻交织
- **色彩**: 淡紫底色 + 深紫强调色
- **适用场景**: 追求艺术气息和优雅感的用户

### 3. Ocean Blue（海洋蓝）
- **ID**: `ocean-blue`
- **特点**: 深邃蓝调，沉浸式聆听
- **色彩**: 浅蓝底色 + 青色强调色
- **适用场景**: 需要专注和沉静氛围的用户

### 4. Forest Green（森林绿）
- **ID**: `forest-green`
- **特点**: 清新绿意，自然舒缓
- **色彩**: 淡绿底色 + 深绿强调色
- **适用场景**: 喜欢自然风格和护眼配色的用户

### 5. Sunset Orange（日落橙）
- **ID**: `sunset-orange`
- **特点**: 日落暖橙，充满活力
- **色彩**: 暖橙底色 + 深橙强调色
- **适用场景**: 追求活力和温暖感的用户

## 二、在线主题商店

### 2.1 架构设计

主题商店采用分层架构：

```
presentation/     - UI 层（ThemeStorePage）
  └─ theme_store_page.dart
application/      - 业务逻辑层（ThemeStoreController）
  └─ theme_store_controller.dart
domain/           - 领域模型（ThemeStoreItem）
  └─ theme_store_item.dart
data/             - 数据层（ThemeStoreRepository）
  └─ theme_store_repository.dart
```

### 2.2 核心功能

#### 主题浏览
- 展示精选主题列表
- 显示主题预览色板
- 显示作者、下载量、评分等元信息
- 支持标签分类

#### 主题搜索
- 实时搜索主题名称
- 搜索主题描述
- 按标签筛选

#### 主题下载与安装
1. 用户点击"下载"按钮
2. 从服务器下载主题包（模拟实现）
3. 自动校验主题包格式
4. 安装到本地存储
5. 提示用户是否立即应用

#### 主题管理
- 已安装主题显示"已安装"标记
- 当前使用主题显示"使用中"标记
- 支持一键应用已安装主题

### 2.3 模拟数据

当前实现使用 `MockThemeStoreRepository` 提供模拟数据，包含 6 套精选主题：

1. **Midnight Blue** - 午夜蓝调
2. **Cherry Blossom** - 樱花飘落
3. **Coffee Cream** - 咖啡奶油
4. **Mint Fresh** - 薄荷清新
5. **Lavender Dream** - 薰衣草梦境
6. **Golden Hour** - 黄金时刻

每个主题包含完整的元数据和主题包内容，为后续接入真实 API 预留了接口。

## 三、技术实现

### 3.1 文件结构

```
mobile/lib/
├── theme/
│   ├── builtin/
│   │   ├── nora_light_theme.dart          # 原有主题
│   │   ├── sakura_pink_theme.dart         # 新增
│   │   ├── purple_dream_theme.dart        # 新增
│   │   ├── ocean_blue_theme.dart          # 新增
│   │   ├── forest_green_theme.dart        # 新增
│   │   └── sunset_orange_theme.dart       # 新增
│   ├── theme_registry.dart                # 更新：注册新主题
│   └── ...
└── features/
    └── theme_store/
        ├── presentation/
        │   └── theme_store_page.dart      # 主题商店页面
        ├── application/
        │   └── theme_store_controller.dart # 商店控制器
        ├── domain/
        │   └── theme_store_item.dart      # 主题商店数据模型
        └── data/
            └── theme_store_repository.dart # 主题商店仓库
```

### 3.2 路由配置

在 `app_router.dart` 中添加了主题商店路由：

```dart
'/settings/theme/store' -> ThemeStorePage
```

### 3.3 状态管理

使用 Riverpod 进行状态管理：

- `themeStoreControllerProvider` - 主题商店状态
- `isThemeInstalledProvider` - 检查主题是否已安装
- `themeControllerProvider` - 主题控制器（已有）

## 四、用户体验

### 4.1 主题切换流程

1. 用户进入"设置" → "主题设置"
2. 查看当前主题和已安装主题
3. 点击"进入主题商店"
4. 浏览或搜索主题
5. 点击"下载"安装主题
6. 选择"应用"或"稍后"
7. 主题立即生效（带动画过渡）

### 4.2 UI 特性

- **主题预览色块**: 2x2 色板展示主题关键颜色
- **悬停效果**: 卡片悬停时轻微右移
- **加载状态**: 下载和安装过程有明确的进度提示
- **错误处理**: 失败时显示可读的错误信息和重试按钮
- **响应式设计**: 适配不同屏幕尺寸

## 五、后续扩展

### 5.1 接入真实 API

当前使用 `MockThemeStoreRepository`，后续可以创建 `HttpThemeStoreRepository` 实现：

```dart
class HttpThemeStoreRepository implements ThemeStoreRepository {
  @override
  Future<List<ThemeStoreItem>> fetchThemes() async {
    // 从服务器获取主题列表
    final response = await dio.get('/api/themes');
    return (response.data as List)
        .map((json) => ThemeStoreItem.fromJson(json))
        .toList();
  }
  
  @override
  Future<String> downloadTheme(String themeId) async {
    // 下载主题包
    final response = await dio.get('/api/themes/$themeId/download');
    return response.data;
  }
}
```

### 5.2 功能增强

- [ ] 主题预览功能（点击预览不安装）
- [ ] 主题收藏和排序
- [ ] 用户评分和评论
- [ ] 主题分类筛选（深色/浅色、风格等）
- [ ] 主题创建和导出工具
- [ ] 主题分享功能
- [ ] 自动更新已安装主题
- [ ] 离线缓存优化

### 5.3 深色主题支持

当前所有主题都是浅色系，未来可以支持深色主题：

1. 在 `ThemeBundleCodec.parse` 中移除深色主题的校验限制
2. 添加深色主题的 token 配置
3. 根据系统主题自动切换
4. 支持浅色/深色成对主题

## 六、测试建议

### 6.1 手动测试清单

- [ ] 查看所有内置主题能否正常切换
- [ ] 进入主题商店，列表正常加载
- [ ] 搜索功能正常工作
- [ ] 下载并安装一个主题
- [ ] 应用已安装主题
- [ ] 卸载主题
- [ ] 恢复默认主题
- [ ] 网络错误时的错误提示
- [ ] 安装失败时的错误处理

### 6.2 自动化测试

建议添加以下测试：

```dart
// 主题商店控制器测试
testWidgets('should load themes on init', ...);
testWidgets('should download and install theme', ...);
testWidgets('should handle download errors', ...);

// 主题切换测试
testWidgets('should switch between themes', ...);
testWidgets('should persist theme selection', ...);
```

## 七、性能优化

- 主题列表使用懒加载
- 主题包下载使用缓存
- 色板预览使用轻量级实现
- 避免不必要的重建

## 八、总结

本次实现为 NoraMusic 带来了完整的主题系统和在线商店功能：

✅ **5 套新内置主题** - 丰富的视觉选择
✅ **在线主题商店** - 完整的浏览、下载、安装流程
✅ **统一的架构** - 内置主题与第三方主题走相同路径
✅ **良好的扩展性** - 易于接入真实 API 和添加新功能
✅ **优秀的用户体验** - 流畅的交互和清晰的反馈

---

**实现日期**: 2026-09-29
**实现者**: Claude (AI Assistant)
