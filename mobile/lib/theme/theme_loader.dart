import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题包加载结果:一个主题解压目录及其解析产物。
class LoadedThemePackage {
  /// 构造加载结果;各字段与主题目录中的文件一一对应。
  const LoadedThemePackage({
    required this.themeId,
    required this.themeDir,
    required this.manifest,
    required this.tokens,
    required this.assets,
  });

  /// 主题 id。
  final String themeId;
  /// 主题包解压后的本地目录。
  final Directory themeDir;
  /// manifest.json 的解析结果;缺省清单时为 null。
  final ThemePackageManifest? manifest;
  /// theme.json 解析出的完整 token。
  final NoraThemeTokens tokens;
  /// manifest 声明的资源配置(字体/背景等);可为 null。
  final ThemeAssets? assets;
}

/// 扩展的主题加载器，支持压缩包主题
class ExtendedThemeLoader {
  /// 从主题包目录加载主题
  static Future<LoadedThemePackage> loadFromDirectory(
    String themeId,
    Directory themeDir,
  ) async {
    // 读取清单
    final manifest = await ThemePackageLoader.readManifest(themeDir);

    // 读取主题配置
    final config = await ThemePackageLoader.readThemeConfig(themeDir);

    // 解析 assets
    final assets = config['assets'] != null
        ? ThemeAssets.fromJson(config['assets'] as Map<String, dynamic>)
        : null;

    // 加载自定义字体
    if (assets?.fonts.isNotEmpty ?? false) {
      await _loadCustomFonts(themeDir, assets!.fonts);
    }

    // 构建 ThemeTokens
    final tokens = await _buildThemeTokens(themeDir, config, assets);

    return LoadedThemePackage(
      themeId: themeId,
      themeDir: themeDir,
      manifest: manifest,
      tokens: tokens,
      assets: assets,
    );
  }

  /// 从文件加载主题包并安装
  static Future<LoadedThemePackage> installAndLoad(
    File packageFile,
    String themeId,
  ) async {
    // 解压主题包
    final themeDir = await ThemePackageLoader.extractThemePackage(
      packageFile,
      themeId,
    );

    // 验证主题包
    if (!await ThemePackageLoader.validateThemePackage(themeDir)) {
      throw Exception('Invalid theme package');
    }

    // 加载主题
    return loadFromDirectory(themeId, themeDir);
  }

  /// 从 assets 加载内置主题包
  static Future<LoadedThemePackage> loadBuiltinPackage(
    String assetPath,
    String themeId,
  ) async {
    // 解压内置主题包
    final themeDir = await ThemePackageLoader.extractBuiltinThemePackage(
      assetPath,
      themeId,
    );

    // 加载主题
    return loadFromDirectory(themeId, themeDir);
  }

  /// 加载自定义字体
  static Future<void> _loadCustomFonts(
    Directory themeDir,
    Map<String, FontAsset> fonts,
  ) async {
    for (final entry in fonts.entries) {
      final fontAsset = entry.value;
      final fontPath = ThemePackageLoader.resolveAssetPath(
        themeDir,
        fontAsset.path,
      );
      final fontFile = File(fontPath);

      if (await fontFile.exists()) {
        try {
          final fontFamily = fontAsset.family ?? entry.key;

          final fontBytes = await fontFile.readAsBytes();
          final fontLoader = FontLoader(fontFamily);
          fontLoader.addFont(Future.value(fontBytes.buffer.asByteData()));
          await fontLoader.load();

          debugPrint('Loaded custom font: $fontFamily from ${fontFile.path}');
        } catch (e) {
          debugPrint('Failed to load font ${entry.key}: $e');
        }
      }
    }
  }

  /// 构建 ThemeTokens
  static Future<NoraThemeTokens> _buildThemeTokens(
    Directory themeDir,
    Map<String, dynamic> config,
    ThemeAssets? assets,
  ) async {
    // 处理背景图片路径
    String? backgroundImage = config['backgroundImage'] as String?;
    debugPrint('Original backgroundImage from theme.json: $backgroundImage');

    // 如果是本地资源，转换为绝对路径
    if (backgroundImage != null && !backgroundImage.startsWith('http')) {
      if (await ThemePackageLoader.assetExists(themeDir, backgroundImage)) {
        backgroundImage =
            'file://${ThemePackageLoader.resolveAssetPath(themeDir, backgroundImage)}';
        debugPrint(
          'Converted backgroundImage to absolute path: $backgroundImage',
        );
      }
    }

    // 如果 assets 中定义了 background，优先使用
    debugPrint('assets?.background from manifest: ${assets?.background}');
    if (assets?.background != null) {
      final bgPath = assets!.background!;
      if (await ThemePackageLoader.assetExists(themeDir, bgPath)) {
        backgroundImage =
            'file://${ThemePackageLoader.resolveAssetPath(themeDir, bgPath)}';
        debugPrint(
          'Using background from manifest.json assets: $backgroundImage',
        );
      } else {
        debugPrint('Background file from manifest does not exist: $bgPath');
      }
    }

    // 创建修改后的配置
    final modifiedConfig = Map<String, dynamic>.from(config);
    if (backgroundImage != null) {
      modifiedConfig['backgroundImage'] = backgroundImage;
    }

    debugPrint('Final backgroundImage to be used: $backgroundImage');

    // 播放页/歌词页 image 背景:player.background / player.lyricsBackground 下的
    // backgroundImage 同样解析为绝对路径。
    final player = config['player'];
    if (player is Map) {
      final resolvedPlayer = Map<String, dynamic>.from(player);
      var changed = false;
      for (final key in const ['background', 'lyricsBackground']) {
        final section = player[key];
        final image = section is Map ? section['backgroundImage'] : null;
        if (image is String &&
            !image.contains('://') &&
            await ThemePackageLoader.assetExists(themeDir, image)) {
          resolvedPlayer[key] = {
            ...Map<String, dynamic>.from(section),
            'backgroundImage':
                'file://${ThemePackageLoader.resolveAssetPath(themeDir, image)}',
          };
          changed = true;
        }
      }
      if (changed) modifiedConfig['player'] = resolvedPlayer;
    }

    // 使用现有的 fromJson 方法
    return NoraThemeTokens.fromJson(modifiedConfig);
  }

  /// 创建资源解析器
  static ThemeAssetResolver createAssetResolver(Directory themeDir) {
    return ThemeAssetResolver(themeDir);
  }
}

/// 主题资源解析器
class ThemeAssetResolver {
  /// 绑定一个主题目录来解析其相对资源路径。
  const ThemeAssetResolver(this.themeDir);

  /// 资源所在的主题目录。
  final Directory themeDir;

  /// 解析资源路径
  String resolvePath(String relativePath) {
    return ThemePackageLoader.resolveAssetPath(themeDir, relativePath);
  }

  /// 获取 ImageProvider
  ImageProvider resolveImage(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return NetworkImage(path);
    } else if (path.startsWith('file://')) {
      return FileImage(File(path.substring(7)));
    } else {
      final fullPath = resolvePath(path);
      return FileImage(File(fullPath));
    }
  }

  /// 检查资源是否存在
  Future<bool> exists(String relativePath) {
    return ThemePackageLoader.assetExists(themeDir, relativePath);
  }

  /// 读取资源为字节数组
  Future<List<int>> readBytes(String relativePath) {
    return ThemePackageLoader.readAssetBytes(themeDir, relativePath);
  }

  /// 加载图片
  Future<ui.Image> loadImage(String relativePath) async {
    final bytes = await readBytes(relativePath);
    final uint8List = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final codec = await ui.instantiateImageCodec(uint8List);
    final frame = await codec.getNextFrame();
    return frame.image;
  }
}
