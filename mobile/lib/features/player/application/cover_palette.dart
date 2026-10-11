import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 从封面提取的配色,供播放页背景、光晕、歌词页使用。
class CoverPalette {
  /// 以主色与两个辅色构造取色结果。
  const CoverPalette({
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });

  final Color primary;
  final Color secondary;
  final Color tertiary;

  /// 按主、辅、三级顺序返回配色列表。
  List<Color> get colors => [primary, secondary, tertiary];

  /// 三个配色全部相同视为同一取色结果,供 provider 缓存比较使用。
  @override
  bool operator ==(Object other) =>
      other is CoverPalette &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.tertiary == tertiary;

  /// 与 [operator ==] 一致的哈希,基于三个配色计算。
  @override
  int get hashCode => Object.hash(primary, secondary, tertiary);
}

/// 封面取色函数签名,注入后便于测试替换真实解码。
typedef CoverPaletteExtractor = Future<CoverPalette?> Function(ImageProvider image);

/// 封面取色服务。按 [ImageProvider] 缓存结果,同一张封面只解码一次。
class CoverPaletteService {
  /// 创建取色服务;[extractor] 可注入以便测试,[capacity] 为缓存的封面数量上限。
  CoverPaletteService({CoverPaletteExtractor? extractor, this.capacity = 48})
    : _extractor = extractor ?? extractCoverPalette;

  final CoverPaletteExtractor _extractor;
  /// 缓存容量,超出后淘汰最早写入的条目。
  final int capacity;
  // Map 字面量保持插入顺序,用作 LRU。
  final _cache = <ImageProvider, Future<CoverPalette?>>{};

  /// 返回指定封面的取色结果,命中缓存时把条目移到 LRU 末尾。
  Future<CoverPalette?> paletteFor(ImageProvider image) {
    final cached = _cache.remove(image);
    if (cached != null) {
      _cache[image] = cached;
      return cached;
    }
    final future = _extract(image);
    _cache[image] = future;
    // 失败结果不缓存,下次进入播放页可以重试。
    unawaited(future.then((value) {
      if (value == null && identical(_cache[image], future)) {
        _cache.remove(image);
      }
    }));
    while (_cache.length > capacity) {
      _cache.remove(_cache.keys.first);
    }
    return future;
  }

  // 用 try 而不是 catchError:提取器的实际返回类型可能是非空 Future,
  // catchError 返回 null 会在运行时报错。
  Future<CoverPalette?> _extract(ImageProvider image) async {
    try {
      return await _extractor(image);
    } catch (_) {
      return null;
    }
  }
}

/// 全局封面取色服务实例,承载跨页面的取色缓存。
final coverPaletteServiceProvider = Provider<CoverPaletteService>(
  (ref) => CoverPaletteService(),
);

/// 当前封面的配色;封面缺失、加载失败或仍在解码时为 null,调用方自行回退。
final coverPaletteProvider = FutureProvider.autoDispose
    .family<CoverPalette?, ImageProvider>(
      (ref, image) => ref.watch(coverPaletteServiceProvider).paletteFor(image),
    );

/// 以 48×48 解码封面,统计像素后交给 [paletteFromPixels]。
Future<CoverPalette?> extractCoverPalette(ImageProvider image) async {
  final resized = ResizeImage(image, width: 48, height: 48);
  final stream = resized.resolve(ImageConfiguration.empty);
  final completer = Completer<ui.Image?>();
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) completer.complete(info.image.clone());
      info.dispose();
      stream.removeListener(listener);
    },
    onError: (_, _) {
      if (!completer.isCompleted) completer.complete(null);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  final decoded = await completer.future;
  if (decoded == null) return null;
  try {
    final bytes = await decoded.toByteData(format: ui.ImageByteFormat.rawRgba);
    return bytes == null ? null : paletteFromPixels(bytes.buffer.asUint8List());
  } finally {
    decoded.dispose();
  }
}

/// 从 RGBA 像素中选出主色与两个辅色。
///
/// 按 4 bit/通道分桶,桶得分 = 像素数 × (0.3 + 饱和度) × 亮度权重,
/// 偏向饱和、中等亮度的颜色;辅色要求与已选颜色有明显差异,找不到时
/// 由主色调整亮度派生。纯函数,便于测试。
CoverPalette? paletteFromPixels(Uint8List rgba) {
  final buckets = <int, _Bucket>{};
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4);
    (buckets[key] ??= _Bucket()).add(r, g, b);
  }
  if (buckets.isEmpty) return null;

  final ranked = buckets.values.toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  final picked = <Color>[ranked.first.color];
  for (final bucket in ranked.skip(1)) {
    if (picked.length == 3) break;
    final color = bucket.color;
    if (picked.every((p) => _distance(p, color) > 60)) picked.add(color);
  }
  final primary = picked[0];
  final hsl = HSLColor.fromColor(primary);
  Color shift(double delta) => hsl
      .withLightness((hsl.lightness + delta).clamp(0.12, 0.88))
      .toColor();
  return CoverPalette(
    primary: primary,
    secondary: picked.length > 1 ? picked[1] : shift(hsl.lightness > 0.5 ? -0.25 : 0.25),
    tertiary: picked.length > 2 ? picked[2] : shift(hsl.lightness > 0.5 ? -0.4 : 0.4),
  );
}

/// RGB 空间欧氏距离(0~255 分量),用于判断辅色与已选色的差异。
double _distance(Color a, Color b) {
  final dr = (a.r - b.r) * 255, dg = (a.g - b.g) * 255, db = (a.b - b.b) * 255;
  return math.sqrt(dr * dr + dg * dg + db * db);
}

/// 取色时的颜色分桶:累计落入同一 4 bit/通道桶内的像素。
class _Bucket {
  int count = 0;
  int r = 0, g = 0, b = 0;

  /// 记录一个像素的 RGB 分量。
  void add(int r, int g, int b) {
    count++;
    this.r += r;
    this.g += g;
    this.b += b;
  }

  /// 桶内像素的平均色。
  Color get color => Color.fromARGB(255, r ~/ count, g ~/ count, b ~/ count);

  /// 桶得分:像素数 × (0.3 + 饱和度) × 亮度权重,越饱和、亮度适中越高。
  double get score {
    final hsl = HSLColor.fromColor(color);
    // 亮度越接近 0.5 权重越高,过暗/过亮的背景色不容易被选为主色。
    final lightnessWeight = 1 - (hsl.lightness - 0.5).abs() * 1.4;
    return count * (0.3 + hsl.saturation) * lightnessWeight.clamp(0.1, 1.0);
  }
}
