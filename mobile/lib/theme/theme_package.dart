import 'dart:io';
import 'dart:convert';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题包元数据
class ThemePackageManifest {
  const ThemePackageManifest({
    required this.schemaVersion,
    required this.id,
    required this.name,
    required this.version,
    this.author,
    this.description,
    this.license,
    this.previewPath = 'blue_portrait.jpg',
    this.tags = const [],
  });

  final int schemaVersion;
  final String id;
  final String name;
  final String version;
  final ThemeAuthor? author;
  final String? description;
  final String? license;
  final String previewPath;
  final List<String> tags;

  factory ThemePackageManifest.fromJson(Map<String, dynamic> json) {
    return ThemePackageManifest(
      schemaVersion: json['schemaVersion'] as int? ?? 2,
      id: json['id'] as String,
      name: json['name'] as String,
      version: json['version'] as String? ?? '1.0.0',
      author: json['author'] != null
          ? ThemeAuthor.fromJson(json['author'] as Map<String, dynamic>)
          : null,
      description: json['description'] as String?,
      license: json['license'] as String?,
      previewPath: json['preview'] as String? ?? 'blue_portrait.jpg',
      tags: json['tags'] != null
          ? (json['tags'] as List).map((e) => e.toString()).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'id': id,
      'name': name,
      'version': version,
      if (author != null) 'author': author!.toJson(),
      if (description != null) 'description': description,
      if (license != null) 'license': license,
      'preview': previewPath,
      if (tags.isNotEmpty) 'tags': tags,
    };
  }
}

/// 主题作者信息
class ThemeAuthor {
  const ThemeAuthor({required this.name, this.email, this.url});

  final String name;
  final String? email;
  final String? url;

  factory ThemeAuthor.fromJson(Map<String, dynamic> json) {
    return ThemeAuthor(
      name: json['name'] as String,
      email: json['email'] as String?,
      url: json['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      if (email != null) 'email': email,
      if (url != null) 'url': url,
    };
  }
}

/// 主题资源配置
class ThemeAssets {
  const ThemeAssets({
    this.background,
    this.backgroundLayers = const [],
    this.textures = const {},
    this.fonts = const {},
    this.particles,
  });

  final String? background;
  final List<BackgroundLayer> backgroundLayers;
  final Map<String, String> textures;
  final Map<String, FontAsset> fonts;
  final ParticleConfig? particles;

  factory ThemeAssets.fromJson(Map<String, dynamic> json) {
    return ThemeAssets(
      background: json['background'] as String?,
      backgroundLayers: json['backgroundLayers'] != null
          ? (json['backgroundLayers'] as List)
                .map((e) => BackgroundLayer.fromJson(e as Map<String, dynamic>))
                .toList()
          : const [],
      textures: json['textures'] != null
          ? Map<String, String>.from(json['textures'] as Map)
          : const {},
      fonts: json['fonts'] != null
          ? (json['fonts'] as Map).map(
              (key, value) => MapEntry(
                key.toString(),
                value is String
                    ? FontAsset(path: value)
                    : FontAsset.fromJson(value as Map<String, dynamic>),
              ),
            )
          : const {},
      particles: json['particles'] != null
          ? ParticleConfig.fromJson(json['particles'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (background != null) 'background': background,
      if (backgroundLayers.isNotEmpty)
        'backgroundLayers': backgroundLayers.map((e) => e.toJson()).toList(),
      if (textures.isNotEmpty) 'textures': textures,
      if (fonts.isNotEmpty)
        'fonts': fonts.map((key, value) => MapEntry(key, value.toJson())),
      if (particles != null) 'particles': particles!.toJson(),
    };
  }
}

/// 背景图层配置
class BackgroundLayer {
  const BackgroundLayer({
    required this.path,
    this.parallaxSpeed = 1.0,
    this.opacity = 1.0,
    this.blur = 0.0,
  });

  final String path;
  final double parallaxSpeed;
  final double opacity;
  final double blur;

  factory BackgroundLayer.fromJson(Map<String, dynamic> json) {
    return BackgroundLayer(
      path: json['path'] as String,
      parallaxSpeed: (json['parallaxSpeed'] as num?)?.toDouble() ?? 1.0,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      blur: (json['blur'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'path': path,
      'parallaxSpeed': parallaxSpeed,
      'opacity': opacity,
      'blur': blur,
    };
  }
}

/// 字体资源配置
class FontAsset {
  const FontAsset({
    required this.path,
    this.family,
    this.weights = const [400],
  });

  final String path;
  final String? family;
  final List<int> weights;

  factory FontAsset.fromJson(Map<String, dynamic> json) {
    return FontAsset(
      path: json['path'] as String,
      family: json['family'] as String?,
      weights: json['weights'] != null
          ? (json['weights'] as List).map((e) => e as int).toList()
          : const [400],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'path': path,
      if (family != null) 'family': family,
      'weights': weights,
    };
  }
}

/// 粒子配置
class ParticleConfig {
  const ParticleConfig({
    this.enabled = false,
    this.texture,
    this.count = 100,
    this.speed = 1.0,
  });

  final bool enabled;
  final String? texture;
  final int count;
  final double speed;

  factory ParticleConfig.fromJson(Map<String, dynamic> json) {
    return ParticleConfig(
      enabled: json['enabled'] as bool? ?? false,
      texture: json['texture'] as String?,
      count: json['count'] as int? ?? 100,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      if (texture != null) 'texture': texture,
      'count': count,
      'speed': speed,
    };
  }
}

/// 主题包加载器
class ThemePackageLoader {
  static const int maxPackageBytes = 128 * 1024 * 1024;

  /// 获取主题存储目录
  static Future<Directory> getThemesDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final themesDir = Directory(path.join(appDir.path, 'themes'));
    if (!await themesDir.exists()) {
      await themesDir.create(recursive: true);
    }
    return themesDir;
  }

  /// 获取特定主题的目录
  static Future<Directory> getThemeDirectory(String themeId) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(themeId)) {
      throw const FormatException('Invalid theme ID');
    }
    final themesDir = await getThemesDirectory();
    return Directory(path.join(themesDir.path, themeId));
  }

  /// 解压主题包
  static Future<Directory> extractThemePackage(
    File packageFile,
    String themeId,
  ) async {
    final themeDir = await getThemeDirectory(themeId);

    if (await packageFile.length() > maxPackageBytes) {
      throw const FormatException('Theme too large');
    }
    final bytes = await packageFile.readAsBytes();
    final archive = validateStaticArchive(bytes);
    final parent = themeDir.parent;
    final staging = await parent.createTemp('.theme-staging-');
    try {
      for (final entry in archive) {
        if (!entry.isFile) continue;
        final file = File(path.join(staging.path, entry.name));
        await file.create(recursive: true);
        await file.writeAsBytes(entry.content as List<int>);
      }
      final config = await readThemeConfig(staging);
      if (config['colors'] is! Map || (config['colors'] as Map).isEmpty) {
        throw const FormatException('Theme colors required');
      }
      NoraThemeTokens.fromJson(config);
      await _replaceDirectory(staging, themeDir);
      return themeDir;
    } catch (_) {
      if (await staging.exists()) await staging.delete(recursive: true);
      rethrow;
    }
  }

  /// 读取并校验主题包 manifest。调用方可在落盘前获得稳定的主题 id。
  static ThemePackageManifest readManifestFromBytes(List<int> bytes) {
    final archive = validateStaticArchive(bytes);
    final entry = archive.findFile('manifest.json');
    if (entry == null || entry.size > 64 * 1024) {
      throw const FormatException('Theme metadata missing');
    }
    final json = jsonDecode(utf8.decode(entry.content as List<int>));
    if (json is! Map) throw const FormatException('Invalid theme manifest');
    return ThemePackageManifest.fromJson(Map<String, dynamic>.from(json));
  }

  static Future<void> _replaceDirectory(
    Directory staging,
    Directory target,
  ) async {
    if (!await target.exists()) {
      await staging.rename(target.path);
      return;
    }

    final backupPath = path.join(
      target.parent.path,
      '.theme-backup-${DateTime.now().microsecondsSinceEpoch}',
    );
    final backup = Directory(backupPath);
    await target.rename(backup.path);
    try {
      await staging.rename(target.path);
      await backup.delete(recursive: true);
    } catch (_) {
      if (await target.exists()) await target.delete(recursive: true);
      await backup.rename(target.path);
      rethrow;
    }
  }

  static bool safeRelativePath(String name) =>
      name.isNotEmpty &&
      name.length <= 240 &&
      !name.contains(RegExp(r'[\\:\x00]')) &&
      !path.isAbsolute(name) &&
      path.posix.normalize(name) == name &&
      name != '..' &&
      !name.startsWith('../');

  static Archive validateStaticArchive(List<int> bytes) {
    if (bytes.length > maxPackageBytes) {
      throw const FormatException('Theme too large');
    }
    final directory = ZipDirectory.read(InputStream(bytes));
    if (directory.fileHeaders.length > 512) {
      throw const FormatException('Too many theme files');
    }
    // Inspect compressed and declared expanded sizes before touching content.
    var expanded = 0;
    for (final header in directory.fileHeaders) {
      final mode = (header.externalFileAttributes ?? 0) >> 16;
      final type = mode & 0xF000;
      if (type != 0 && type != 0x8000 && type != 0x4000) {
        throw const FormatException('Unsafe theme entry');
      }
      final file = header.file!;
      final size = file.uncompressedSize ?? 0;
      final compressed = file.compressedSize ?? 0;
      if (size > 32 * 1024 * 1024 ||
          size > 200 * (compressed < 1 ? 1 : compressed)) {
        throw const FormatException('Theme expansion limit');
      }
      expanded += size;
      if (expanded > maxPackageBytes) {
        throw const FormatException('Theme expansion limit');
      }
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = <String>{};
    for (final entry in archive) {
      final name = entry.name.replaceFirst(RegExp(r'/$'), '');
      if (!safeRelativePath(name) ||
          !names.add(name.toLowerCase()) ||
          entry.isSymbolicLink) {
        throw const FormatException('Unsafe theme path');
      }
      if (entry.isFile &&
          !const {
            '.json',
            '.png',
            '.jpg',
            '.jpeg',
            '.webp',
            '.ttf',
            '.otf',
          }.contains(path.extension(name).toLowerCase())) {
        throw const FormatException('Unsupported theme file');
      }
    }
    Map<String, dynamic> jsonFile(String name, int limit) {
      final entry = archive.findFile(name);
      if (entry == null || entry.size > limit) {
        throw const FormatException('Theme metadata missing');
      }
      return Map<String, dynamic>.from(
        jsonDecode(utf8.decode(entry.content as List<int>)) as Map,
      );
    }

    final manifest = jsonFile('manifest.json', 64 * 1024);
    if (manifest['schemaVersion'] != 2 ||
        manifest['id'] is! String ||
        !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$')
            .hasMatch(manifest['id'] as String)) {
      throw const FormatException('Invalid theme manifest');
    }
    final config = jsonFile('theme.json', 1024 * 1024);
    void walk(Object? value, String key) {
      if (value is Map) {
        for (final entry in value.entries) {
          final k = entry.key.toString();
          if (k.toLowerCase().startsWith('script') ||
              k.toLowerCase().endsWith('script') ||
              k.toLowerCase().startsWith('lua')) {
            throw const FormatException('Theme scripts disabled');
          }
          walk(entry.value, k);
        }
      } else if (value is List) {
        for (final item in value) {
          walk(item, key);
        }
      } else if (value is String) {
        if (value.contains('://') ||
            value.startsWith('file:') ||
            value.startsWith('data:')) {
          throw const FormatException('External theme resource');
        }
        if (const {
              'path',
              'background',
              'backgroundImage',
              'preview',
            }.contains(key) &&
            (!safeRelativePath(value) || archive.findFile(value) == null)) {
          throw const FormatException('Missing theme resource');
        }
      }
    }

    walk(config, '');
    walk(manifest, '');
    return archive;
  }

  /// 从 assets 复制内置主题包
  static Future<Directory> extractBuiltinThemePackage(
    String assetPath,
    String themeId,
  ) async {
    final themeDir = await getThemeDirectory(themeId);

    // 如果目录已存在且不为空，跳过解压
    if (await themeDir.exists()) {
      final files = await themeDir.list().toList();
      if (files.isNotEmpty) {
        return themeDir;
      }
    }

    await themeDir.create(recursive: true);

    // 加载 asset 中的 ZIP 文件
    final ByteData data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List();
    final archive = ZipDecoder().decodeBytes(bytes);

    // 解压所有文件
    for (final file in archive) {
      final filename = file.name;
      final filePath = path.join(themeDir.path, filename);

      if (file.isFile) {
        final outFile = File(filePath);
        await outFile.create(recursive: true);
        await outFile.writeAsBytes(file.content as List<int>);
      } else {
        await Directory(filePath).create(recursive: true);
      }
    }

    return themeDir;
  }

  /// 验证主题包结构
  static Future<bool> validateThemePackage(Directory themeDir) async {
    // 检查必需文件
    final manifestFile = File(path.join(themeDir.path, 'manifest.json'));
    final themeFile = File(path.join(themeDir.path, 'theme.json'));

    if (!await manifestFile.exists() && !await themeFile.exists()) {
      return false;
    }

    return true;
  }

  /// 读取主题配置文件
  static Future<Map<String, dynamic>> readThemeConfig(
    Directory themeDir,
  ) async {
    // 优先读取 theme.json
    final themeFile = File(path.join(themeDir.path, 'theme.json'));
    if (await themeFile.exists()) {
      final content = await themeFile.readAsString();
      return Map<String, dynamic>.from(
        // ignore: avoid_dynamic_calls
        const JsonCodec().decode(content) as Map,
      );
    }

    throw Exception('theme.json not found in theme package');
  }

  /// 读取主题清单
  static Future<ThemePackageManifest?> readManifest(Directory themeDir) async {
    final manifestFile = File(path.join(themeDir.path, 'manifest.json'));
    if (!await manifestFile.exists()) {
      return null;
    }

    final content = await manifestFile.readAsString();
    final json = Map<String, dynamic>.from(
      // ignore: avoid_dynamic_calls
      const JsonCodec().decode(content) as Map,
    );
    return ThemePackageManifest.fromJson(json);
  }

  /// 获取资源文件路径
  static String resolveAssetPath(Directory themeDir, String relativePath) {
    if (!safeRelativePath(relativePath)) {
      throw const FormatException('Unsafe theme resource path');
    }
    return path.join(themeDir.path, relativePath);
  }

  /// 检查资源文件是否存在
  static Future<bool> assetExists(
    Directory themeDir,
    String relativePath,
  ) async {
    final file = File(resolveAssetPath(themeDir, relativePath));
    return file.exists();
  }

  /// 读取资源文件为字节数组
  static Future<Uint8List> readAssetBytes(
    Directory themeDir,
    String relativePath,
  ) async {
    final file = File(resolveAssetPath(themeDir, relativePath));
    return file.readAsBytes();
  }

  /// 清理主题（删除主题目录）
  static Future<void> removeTheme(String themeId) async {
    final themeDir = await getThemeDirectory(themeId);
    if (await themeDir.exists()) {
      await themeDir.delete(recursive: true);
    }
  }

  /// 列出所有已安装的主题
  static Future<List<String>> listInstalledThemes() async {
    final themesDir = await getThemesDirectory();
    final List<String> themeIds = [];

    await for (final entity in themesDir.list()) {
      if (entity is Directory) {
        final themeId = path.basename(entity.path);
        // 验证是否是有效的主题包
        if (await validateThemePackage(entity)) {
          themeIds.add(themeId);
        }
      }
    }

    return themeIds;
  }
}
