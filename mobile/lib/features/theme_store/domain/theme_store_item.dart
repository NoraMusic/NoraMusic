import 'package:flutter/material.dart';

/// 主题商店中的一个主题项。
///
/// 包含主题的元数据、预览信息和下载状态。在线主题与本地主题的区别在于
/// 需要先下载才能安装，下载后的主题包会被缓存。
@immutable
class ThemeStoreItem {
  /// 构造主题商店条目；必填字段与服务端主题列表响应的核心元数据一一对应。
  const ThemeStoreItem({
    required this.id,
    required this.name,
    required this.description,
    required this.author,
    required this.version,
    required this.previewColors,
    required this.downloadUrl,
    this.coverImageUrl,
    this.downloads = 0,
    this.rating = 0.0,
    this.tags = const [],
    this.brightnessSupport = 'light',
    this.category,
    this.isPackage = false,
    this.packageSize,
    this.remoteMetadata,
  });

  /// 主题唯一标识，与主题包内的 id 一致。
  final String id;

  /// 主题展示名称。
  final String name;

  /// 主题描述，一句话说明主题特点。
  final String description;

  /// 主题作者。
  final String author;

  /// 主题版本号。
  final String version;

  /// 预览色板，用于在列表中展示主题的视觉特征。
  /// 通常包含 [canvas, accent, textPrimary] 等关键颜色。
  final List<int> previewColors;

  /// 主题包下载地址（.noratheme 文件）。
  final String downloadUrl;

  /// 封面图片 URL，可选。
  final String? coverImageUrl;

  /// 下载次数。
  final int downloads;

  /// 评分 (0.0 - 5.0)。
  final double rating;

  /// 标签，如 ['简约', '深色', '高对比']。
  final List<String> tags;

  /// 主题支持的外观模式：'light'（仅浅色）、'dark'（仅深色）、'dual'（双色）
  final String brightnessSupport;

  /// 主题分类，如 'anime'（二次元）、'chinese'（国风）、'minimal'（极简）等
  final String? category;

  /// 是否是压缩包主题（v2）
  final bool isPackage;

  /// 包大小（如 "4.2MB"），仅压缩包主题有效
  final String? packageSize;
  /// 远程主题元数据：后端 base、实例标识、服务端主题 ID、版本、sha256、大小等
  /// 身份与校验信息，用于主题更新比对和下载校验；非远程主题为 null。
  final Map<String, dynamic>? remoteMetadata;

  /// 复制条目并覆盖指定字段。
  /// remoteMetadata 不在覆盖参数中、原样保留，防止调用方绕过更新检查的
  /// 身份校验把条目伪装成另一个后端的主题。
  ThemeStoreItem copyWith({
    String? id,
    String? name,
    String? description,
    String? author,
    String? version,
    List<int>? previewColors,
    String? downloadUrl,
    String? coverImageUrl,
    int? downloads,
    double? rating,
    List<String>? tags,
    String? brightnessSupport,
    String? category,
    bool? isPackage,
    String? packageSize,
  }) => ThemeStoreItem(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    author: author ?? this.author,
    version: version ?? this.version,
    previewColors: previewColors ?? this.previewColors,
    downloadUrl: downloadUrl ?? this.downloadUrl,
    coverImageUrl: coverImageUrl ?? this.coverImageUrl,
    downloads: downloads ?? this.downloads,
    rating: rating ?? this.rating,
    tags: tags ?? this.tags,
    brightnessSupport: brightnessSupport ?? this.brightnessSupport,
    category: category ?? this.category,
    isPackage: isPackage ?? this.isPackage,
    packageSize: packageSize ?? this.packageSize,
    remoteMetadata: remoteMetadata,
  );

  /// 从 JSON（服务端主题列表行或本地缓存）构造条目，可空字段缺失时回退为安全默认值。
  factory ThemeStoreItem.fromJson(Map<String, dynamic> json) {
    return ThemeStoreItem(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      author: json['author'] as String? ?? 'Unknown',
      version: json['version'] as String? ?? '1.0.0',
      previewColors:
          (json['previewColors'] as List<dynamic>?)
              ?.map((e) => e as int)
              .toList() ??
          [],
      downloadUrl: json['downloadUrl'] as String,
      coverImageUrl: json['coverImageUrl'] as String?,
      downloads: json['downloads'] as int? ?? 0,
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          [],
      brightnessSupport: json['brightnessSupport'] as String? ?? 'light',
      category: json['category'] as String?,
      isPackage: json['isPackage'] as bool? ?? false,
      packageSize: json['packageSize'] as String?,
      remoteMetadata: json['remoteMetadata'] as Map<String, dynamic>?,
    );
  }

  /// 序列化条目为 JSON；category 为空时省略该键。
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'author': author,
    'version': version,
    'previewColors': previewColors,
    'downloadUrl': downloadUrl,
    'coverImageUrl': coverImageUrl,
    'downloads': downloads,
    'rating': rating,
    'tags': tags,
    'brightnessSupport': brightnessSupport,
    if (category != null) 'category': category,
    'isPackage': isPackage,
    'packageSize': packageSize,
    'remoteMetadata': remoteMetadata,
  };

  /// 判断主题是否支持指定的外观模式
  bool supportsBrightness(String mode) {
    if (brightnessSupport == 'dual') return true;
    return brightnessSupport == mode;
  }

  /// 获取外观支持的显示文本
  String get brightnessLabel => switch (brightnessSupport) {
    'light' => '浅色',
    'dark' => '深色',
    'dual' => '浅色/深色',
    _ => '未知',
  };

  /// 获取外观支持的图标
  IconData get brightnessIcon => switch (brightnessSupport) {
    'light' => Icons.light_mode_rounded,
    'dark' => Icons.dark_mode_rounded,
    'dual' => Icons.brightness_auto_rounded,
    _ => Icons.help_outline_rounded,
  };
}
