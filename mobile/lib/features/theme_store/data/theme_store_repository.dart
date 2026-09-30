import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:path_provider/path_provider.dart';
///
/// 负责从服务器获取主题列表、下载主题包。本期先用模拟数据，
/// 为后续接入真实 API 预留接口。
abstract class ThemeStoreRepository {
  /// 获取主题商店列表。
  Future<List<ThemeStoreItem>> fetchThemes();

  /// 下载指定主题的主题包内容。
  ///
  /// 对于 Pro 主题包，返回临时文件路径（从 assets 复制）。
  /// 对于普通主题，返回 JSON 字符串。
  Future<String> downloadTheme(String themeId);

  /// 搜索主题。
  Future<List<ThemeStoreItem>> searchThemes(String query);
}

/// 模拟实现，用于开发和测试。
///
/// 提供一组精选主题，展示主题商店的完整交互流程。后续替换为
/// 真实的网络请求实现。
class MockThemeStoreRepository implements ThemeStoreRepository {
  @override
  Future<List<ThemeStoreItem>> fetchThemes() async {
    // 模拟网络延迟
    await Future.delayed(const Duration(milliseconds: 800));

    return _mockThemes;
  }

  @override
  Future<String> downloadTheme(String themeId) async {
    await Future.delayed(const Duration(milliseconds: 1200));

    // Pro 主题包需要从 assets 复制到临时文件
    final proThemes = {
      'cosmic-universe-pro': 'assets/themes/cosmic-universe-pro.noratheme',
      'ink-wash-mountains-pro': 'assets/themes/ink-wash-mountains-pro.noratheme',
      'sakura-dream-pro': 'assets/themes/sakura-dream-pro.noratheme',
      'test-scripted-theme': 'assets/themes/test-scripted-theme', // 测试主题（目录格式）
    };

    if (proThemes.containsKey(themeId)) {
      final assetPath = proThemes[themeId]!;

      // 测试主题是目录格式，需要特殊处理
      if (themeId == 'test-scripted-theme') {
        // 返回主题目录路径（以 dir:// 开头标识这是目录路径）
        return 'dir://$assetPath';
      }

      // 从 assets 加载主题包文件
      final byteData = await rootBundle.load(assetPath);

      // 写入临时文件
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/$themeId.noratheme');
      await tempFile.writeAsBytes(byteData.buffer.asUint8List());

      // 返回文件路径（以 file:// 开头标识这是文件路径而非 JSON）
      return 'file://${tempFile.path}';
    }

    // 普通 JSON 主题
    final theme = _mockThemePackages[themeId];
    if (theme == null) {
      throw Exception('主题包不存在: $themeId');
    }
    return theme;
  }

  @override
  Future<List<ThemeStoreItem>> searchThemes(String query) async {
    await Future.delayed(const Duration(milliseconds: 500));

    if (query.isEmpty) return _mockThemes;

    final lowerQuery = query.toLowerCase();
    return _mockThemes.where((theme) {
      return theme.name.toLowerCase().contains(lowerQuery) ||
          theme.description.toLowerCase().contains(lowerQuery) ||
          theme.tags.any((tag) => tag.toLowerCase().contains(lowerQuery));
    }).toList();
  }
}

/// 模拟的主题商店列表。
final List<ThemeStoreItem> _mockThemes = [
  // ==================== 测试主题（Phase 2 脚本系统） ====================
  ThemeStoreItem(
    id: 'test-scripted-theme',
    name: '测试脚本主题 [Dev]',
    description: 'Phase 2 脚本系统测试主题，包含完整的 Lua 生命周期钩子示例，用于验证脚本功能',
    author: 'NoraMusic Dev Team',
    version: '1.0.0',
    previewColors: [0xFF6366F1, 0xFF8B5CF6, 0xFFEC4899, 0xFF3B82F6],
    downloadUrl: 'https://themes.noramusic.app/test-scripted-theme.noratheme',
    downloads: 0,
    rating: 5.0,
    tags: ['测试', '脚本', 'Lua', '开发'],
    isPackage: true,
    packageSize: '50KB',
  ),

  // ==================== 压缩包主题（Pro 版本） ====================
  ThemeStoreItem(
    id: 'cosmic-universe-pro',
    name: '宇宙奇观 Pro',
    description: '深空宇宙主题，多层星空背景，包含星云和星星层，支持视差滚动效果',
    author: 'NoraMusic',
    version: '2.0.0',
    previewColors: [0xFF6366F1, 0xFF8B5CF6, 0xFF0A0E27, 0xFF151B3D],
    downloadUrl: 'https://themes.noramusic.app/cosmic-universe-pro.noratheme',
    downloads: 1250,
    rating: 4.9,
    tags: ['宇宙', '科幻', '星空', '视差', 'Pro'],
    isPackage: true,
    packageSize: '6.8MB',
  ),
  ThemeStoreItem(
    id: 'ink-wash-mountains-pro',
    name: '水墨山水 Pro',
    description: '多层视差水墨山水主题，包含宣纸质感和书法字体，诗意盎然',
    author: 'NoraMusic',
    version: '2.0.0',
    previewColors: [0xFF2C3E50, 0xFF8B7355, 0xFFF5F5DC, 0xFFFAFAF5],
    downloadUrl: 'https://themes.noramusic.app/ink-wash-mountains-pro.noratheme',
    downloads: 980,
    rating: 4.8,
    tags: ['水墨', '中国风', '诗意', '视差', 'Pro'],
    isPackage: true,
    packageSize: '4.2MB',
  ),
  ThemeStoreItem(
    id: 'sakura-dream-pro',
    name: '樱花梦境 Pro',
    description: '浪漫樱花主题，多层樱花树背景，粉色温柔配色，视差效果',
    author: 'NoraMusic',
    version: '2.0.0',
    previewColors: [0xFFFF6B9D, 0xFFFFA8D5, 0xFFFFF5F7, 0xFFFFE8ED],
    downloadUrl: 'https://themes.noramusic.app/sakura-dream-pro.noratheme',
    downloads: 1560,
    rating: 4.9,
    tags: ['樱花', '浪漫', '粉色', '视差', 'Pro'],
    isPackage: true,
    packageSize: '3.5MB',
  ),

  // ==================== 原有 JSON 主题 ====================
  ThemeStoreItem(
    id: 'midnight-blue',
    name: 'Midnight Blue',
    description: '午夜蓝调，深邃而神秘的夜间主题',
    author: 'NoraMusic 设计团队',
    version: '1.0.0',
    previewColors: [0xFFE3F2FD, 0xFF1565C0, 0xFF0D47A1, 0xFF0A1929],
    downloadUrl: 'https://themes.noramusic.app/midnight-blue.noratheme',
    downloads: 1234,
    rating: 4.8,
    tags: ['深邃', '蓝色', '夜间'],
  ),
  ThemeStoreItem(
    id: 'cherry-blossom',
    name: 'Cherry Blossom',
    description: '樱花飘落，春日限定浪漫主题（含背景图片）',
    author: 'Sakura Studio',
    version: '1.2.0',
    previewColors: [0xFFFCE4EC, 0xFFE91E63, 0xFFC2185B, 0xFF4A148C],
    downloadUrl: 'https://themes.noramusic.app/cherry-blossom.noratheme',
    downloads: 2567,
    rating: 4.9,
    tags: ['粉色', '浪漫', '春天', '背景图'],
  ),
  ThemeStoreItem(
    id: 'coffee-cream',
    name: 'Coffee Cream',
    description: '咖啡奶油，温暖舒适的中性主题',
    author: 'Cafe Design',
    version: '1.0.0',
    previewColors: [0xFFF5F5DC, 0xFF8B4513, 0xFF654321, 0xFF3E2723],
    downloadUrl: 'https://themes.noramusic.app/coffee-cream.noratheme',
    downloads: 892,
    rating: 4.6,
    tags: ['棕色', '温暖', '中性'],
  ),
  ThemeStoreItem(
    id: 'mint-fresh',
    name: 'Mint Fresh',
    description: '薄荷清新，夏日限定清爽主题',
    author: 'Fresh Studio',
    version: '1.1.0',
    previewColors: [0xFFE0F2F1, 0xFF00897B, 0xFF00695C, 0xFF004D40],
    downloadUrl: 'https://themes.noramusic.app/mint-fresh.noratheme',
    downloads: 1456,
    rating: 4.7,
    tags: ['绿色', '清新', '夏天'],
  ),
  ThemeStoreItem(
    id: 'lavender-dream',
    name: 'Lavender Dream',
    description: '薰衣草梦境，柔和优雅的紫色系',
    author: 'Dream Design',
    version: '1.0.0',
    previewColors: [0xFFF3E5F5, 0xFF9C27B0, 0xFF7B1FA2, 0xFF4A148C],
    downloadUrl: 'https://themes.noramusic.app/lavender-dream.noratheme',
    downloads: 1789,
    rating: 4.8,
    tags: ['紫色', '优雅', '梦幻'],
  ),
  ThemeStoreItem(
    id: 'golden-hour',
    name: 'Golden Hour',
    description: '黄金时刻，日落时分的温暖光辉（含背景图片）',
    author: 'Sunset Studio',
    version: '1.0.0',
    previewColors: [0xFFFFF8E1, 0xFFFFA726, 0xFFF57C00, 0xFFE65100],
    downloadUrl: 'https://themes.noramusic.app/golden-hour.noratheme',
    downloads: 2103,
    rating: 4.9,
    tags: ['橙色', '温暖', '日落', '背景图'],
  ),
  ThemeStoreItem(
    id: 'starry-night',
    name: 'Starry Night',
    description: '星空之夜，梵高风格的艺术主题（含背景图片）',
    author: 'Art Studio',
    version: '1.0.0',
    previewColors: [0xFF1A237E, 0xFF3949AB, 0xFFFFEB3B, 0xFF0D47A1],
    downloadUrl: 'https://themes.noramusic.app/starry-night.noratheme',
    downloads: 3421,
    rating: 5.0,
    tags: ['深蓝', '艺术', '星空', '背景图'],
  ),
  // 水墨风系列主题
  ThemeStoreItem(
    id: 'ink-wash-mountains',
    name: '水墨山水',
    description: '山水画意境，黑白灰的东方美学（含背景图片）',
    author: '墨韵工作室',
    version: '1.0.0',
    previewColors: [0xFFF5F5F0, 0xFF2C3E50, 0xFF566573, 0xFF1C2833],
    downloadUrl: 'https://themes.noramusic.app/ink-wash-mountains.noratheme',
    downloads: 1876,
    rating: 4.9,
    tags: ['水墨', '东方', '禅意', '背景图'],
  ),
  ThemeStoreItem(
    id: 'bamboo-zen',
    name: '竹韵禅心',
    description: '竹林深处，宁静致远的禅意空间（含背景图片）',
    author: '墨韵工作室',
    version: '1.0.0',
    previewColors: [0xFFF0F4EF, 0xFF4A6741, 0xFF2F4538, 0xFF1B2F23],
    downloadUrl: 'https://themes.noramusic.app/bamboo-zen.noratheme',
    downloads: 2234,
    rating: 4.8,
    tags: ['水墨', '竹子', '禅意', '背景图'],
  ),
  ThemeStoreItem(
    id: 'misty-rain',
    name: '烟雨江南',
    description: '烟雨朦胧，江南水乡的诗意画卷（含背景图片）',
    author: '墨韵工作室',
    version: '1.0.0',
    previewColors: [0xFFEEF2F3, 0xFF546E7A, 0xFF37474F, 0xFF263238],
    downloadUrl: 'https://themes.noramusic.app/misty-rain.noratheme',
    downloads: 3102,
    rating: 5.0,
    tags: ['水墨', '江南', '烟雨', '背景图'],
  ),
];

/// 模拟的主题包内容（实际应用中从服务器下载）。
final Map<String, String> _mockThemePackages = {
  'midnight-blue': '''
{
  "schemaVersion": 1,
  "id": "midnight-blue",
  "name": "Midnight Blue",
  "description": "午夜蓝调，深邃而神秘的夜间主题",
  "brightness": "light",
  "colors": {
    "canvas": "#E3F2FD",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#BBDEFB",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#0D47A1",
    "textSecondary": "#1565C0",
    "textTertiary": "#1976D2",
    "textOnAccent": "#FFFFFF",
    "accent": "#1565C0",
    "accentPress": "#0D47A1",
    "accentSubtle": "#1A1565C0",
    "success": "#00C853",
    "successSubtle": "#1A00C853",
    "warning": "#FFD600",
    "warningSubtle": "#1AFFD600",
    "danger": "#D50000",
    "dangerSubtle": "#1AD50000",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#1565C0",
    "rankFirst": "#FFD600",
    "rankSecond": "#B0BEC5",
    "rankThird": "#8D6E63"
  }
}
''',
  'cherry-blossom': '''
{
  "schemaVersion": 1,
  "id": "cherry-blossom",
  "name": "Cherry Blossom",
  "description": "樱花飘落，春日限定浪漫主题",
  "brightness": "light",
  "backgroundImage": "https://images.unsplash.com/photo-1522383225653-ed111181a951?w=1200&q=80",
  "backgroundImageOpacity": 0.15,
  "backgroundImageBlur": 3.0,
  "colors": {
    "canvas": "#FCE4EC",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#F8BBD0",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#880E4F",
    "textSecondary": "#AD1457",
    "textTertiary": "#C2185B",
    "textOnAccent": "#FFFFFF",
    "accent": "#E91E63",
    "accentPress": "#C2185B",
    "accentSubtle": "#1AE91E63",
    "success": "#00E676",
    "successSubtle": "#1A00E676",
    "warning": "#FFD740",
    "warningSubtle": "#1AFFD740",
    "danger": "#FF1744",
    "dangerSubtle": "#1AFF1744",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#E91E63",
    "rankFirst": "#FFD740",
    "rankSecond": "#B0BEC5",
    "rankThird": "#A1887F"
  }
}
''',
  'coffee-cream': '''
{
  "schemaVersion": 1,
  "id": "coffee-cream",
  "name": "Coffee Cream",
  "description": "咖啡奶油，温暖舒适的中性主题",
  "brightness": "light",
  "colors": {
    "canvas": "#F5F5DC",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#EFEBE9",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#3E2723",
    "textSecondary": "#5D4037",
    "textTertiary": "#6D4C41",
    "textOnAccent": "#FFFFFF",
    "accent": "#8B4513",
    "accentPress": "#654321",
    "accentSubtle": "#1A8B4513",
    "success": "#66BB6A",
    "successSubtle": "#1A66BB6A",
    "warning": "#FFA726",
    "warningSubtle": "#1AFFA726",
    "danger": "#EF5350",
    "dangerSubtle": "#1AEF5350",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#8B4513",
    "rankFirst": "#FFD54F",
    "rankSecond": "#BDBDBD",
    "rankThird": "#A1887F"
  }
}
''',
  'mint-fresh': '''
{
  "schemaVersion": 1,
  "id": "mint-fresh",
  "name": "Mint Fresh",
  "description": "薄荷清新，夏日限定清爽主题",
  "brightness": "light",
  "colors": {
    "canvas": "#E0F2F1",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#B2DFDB",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#004D40",
    "textSecondary": "#00695C",
    "textTertiary": "#00796B",
    "textOnAccent": "#FFFFFF",
    "accent": "#00897B",
    "accentPress": "#00695C",
    "accentSubtle": "#1A00897B",
    "success": "#00C853",
    "successSubtle": "#1A00C853",
    "warning": "#FFAB00",
    "warningSubtle": "#1AFFAB00",
    "danger": "#DD2C00",
    "dangerSubtle": "#1ADD2C00",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#00897B",
    "rankFirst": "#FFD600",
    "rankSecond": "#B0BEC5",
    "rankThird": "#8D6E63"
  }
}
''',
  'lavender-dream': '''
{
  "schemaVersion": 1,
  "id": "lavender-dream",
  "name": "Lavender Dream",
  "description": "薰衣草梦境，柔和优雅的紫色系",
  "brightness": "light",
  "colors": {
    "canvas": "#F3E5F5",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#E1BEE7",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#4A148C",
    "textSecondary": "#6A1B9A",
    "textTertiary": "#7B1FA2",
    "textOnAccent": "#FFFFFF",
    "accent": "#9C27B0",
    "accentPress": "#7B1FA2",
    "accentSubtle": "#1A9C27B0",
    "success": "#00E676",
    "successSubtle": "#1A00E676",
    "warning": "#FFC400",
    "warningSubtle": "#1AFFC400",
    "danger": "#FF1744",
    "dangerSubtle": "#1AFF1744",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#9C27B0",
    "rankFirst": "#FFC400",
    "rankSecond": "#B0BEC5",
    "rankThird": "#8D6E63"
  }
}
''',
  'golden-hour': '''
{
  "schemaVersion": 1,
  "id": "golden-hour",
  "name": "Golden Hour",
  "description": "黄金时刻，日落时分的温暖光辉",
  "brightness": "light",
  "colors": {
    "canvas": "#FFF8E1",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#FFECB3",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#E65100",
    "textSecondary": "#EF6C00",
    "textTertiary": "#F57C00",
    "textOnAccent": "#FFFFFF",
    "accent": "#FFA726",
    "accentPress": "#F57C00",
    "accentSubtle": "#1AFFA726",
    "success": "#76FF03",
    "successSubtle": "#1A76FF03",
    "warning": "#FFAB00",
    "warningSubtle": "#1AFFAB00",
    "danger": "#DD2C00",
    "dangerSubtle": "#1ADD2C00",
    "scrim": "#73000000",
    "shadow": "#0F000000",
    "currentPlaying": "#FFA726",
    "rankFirst": "#FFD600",
    "rankSecond": "#B0BEC5",
    "rankThird": "#8D6E63"
  }
}
''',
  'ink-wash-mountains': '''
{
  "schemaVersion": 1,
  "id": "ink-wash-mountains",
  "name": "水墨山水",
  "description": "山水画意境，黑白灰的东方美学",
  "brightness": "light",
  "fontFamily": "Ma Shan Zheng",
  "backgroundImage": "https://images.unsplash.com/photo-1528459801416-a9e53bbf4e17?w=1920&q=85",
  "backgroundImageOpacity": 0.08,
  "backgroundImageBlur": 0.0,
  "colors": {
    "canvas": "#FAF9F7",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#F0EFE8",
    "hairline": "#15000000",
    "hairlineStrong": "#25000000",
    "textPrimary": "#2C2C2C",
    "textSecondary": "#5A5A5A",
    "textTertiary": "#888888",
    "textOnAccent": "#FFFFFF",
    "accent": "#3C3C3C",
    "accentPress": "#2C2C2C",
    "accentSubtle": "#1A3C3C3C",
    "success": "#4A7C59",
    "successSubtle": "#1A4A7C59",
    "warning": "#C9A063",
    "warningSubtle": "#1AC9A063",
    "danger": "#8B6F6F",
    "dangerSubtle": "#1A8B6F6F",
    "scrim": "#70000000",
    "shadow": "#08000000",
    "currentPlaying": "#3C3C3C",
    "rankFirst": "#C9A063",
    "rankSecond": "#9E9E9E",
    "rankThird": "#7A7A7A"
  }
}
''',
  'bamboo-zen': '''
{
  "schemaVersion": 1,
  "id": "bamboo-zen",
  "name": "竹韵禅心",
  "description": "竹林深处，宁静致远的禅意空间",
  "brightness": "light",
  "fontFamily": "Ma Shan Zheng",
  "backgroundImage": "https://images.unsplash.com/photo-1580287192066-5e3d778c7afd?w=1920&q=85",
  "backgroundImageOpacity": 0.10,
  "backgroundImageBlur": 0.5,
  "colors": {
    "canvas": "#F5F7F4",
    "canvasElevated": "#FAFCF9",
    "surface": "#FAFCF9",
    "surfaceSunken": "#E8EBE5",
    "hairline": "#15000000",
    "hairlineStrong": "#25000000",
    "textPrimary": "#2F3F2F",
    "textSecondary": "#4A5F4A",
    "textTertiary": "#6B7A6B",
    "textOnAccent": "#FFFFFF",
    "accent": "#5A7C5E",
    "accentPress": "#4A6C4E",
    "accentSubtle": "#1A5A7C5E",
    "success": "#52C41A",
    "successSubtle": "#1A52C41A",
    "warning": "#D4B896",
    "warningSubtle": "#1AD4B896",
    "danger": "#8F9E8F",
    "dangerSubtle": "#1A8F9E8F",
    "scrim": "#70000000",
    "shadow": "#08000000",
    "currentPlaying": "#5A7C5E",
    "rankFirst": "#D4B896",
    "rankSecond": "#9FAF9F",
    "rankThird": "#7A8A7A"
  }
}
''',
  'misty-rain': '''
{
  "schemaVersion": 1,
  "id": "misty-rain",
  "name": "烟雨江南",
  "description": "烟雨朦胧，江南水乡的诗意画卷",
  "brightness": "light",
  "fontFamily": "Ma Shan Zheng",
  "backgroundImage": "https://images.unsplash.com/photo-1604869515882-4d10fa4b0492?w=1920&q=85",
  "backgroundImageOpacity": 0.09,
  "backgroundImageBlur": 1.0,
  "colors": {
    "canvas": "#F2F4F5",
    "canvasElevated": "#F8FAFB",
    "surface": "#F8FAFB",
    "surfaceSunken": "#E5E8EA",
    "hairline": "#15000000",
    "hairlineStrong": "#25000000",
    "textPrimary": "#3A4A52",
    "textSecondary": "#5A6A72",
    "textTertiary": "#7A8A92",
    "textOnAccent": "#FFFFFF",
    "accent": "#607D8B",
    "accentPress": "#546E7A",
    "accentSubtle": "#1A607D8B",
    "success": "#5F9EA0",
    "successSubtle": "#1A5F9EA0",
    "warning": "#C9B8A3",
    "warningSubtle": "#1AC9B8A3",
    "danger": "#9FADB5",
    "dangerSubtle": "#1A9FADB5",
    "scrim": "#75000000",
    "shadow": "#10000000",
    "currentPlaying": "#607D8B",
    "rankFirst": "#C9B8A3",
    "rankSecond": "#8FA4AE",
    "rankThird": "#7A8F99"
  }
}
''',
};

final themeStoreRepositoryProvider = Provider<ThemeStoreRepository>((ref) {
  return MockThemeStoreRepository();
});
