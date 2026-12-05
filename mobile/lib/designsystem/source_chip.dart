import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 平台圆形 logo(与原型 srcLogo 一致):聚合为渐变方块格,其余为品牌色+首字。
class SourceLogo extends StatelessWidget {
  /// 创建平台圆形 Logo。
  const SourceLogo({super.key, required this.code, this.size = 26});

  /// 平台代码（如 kw/kg/all）。
  final String code;
  /// Logo 直径。
  final double size;

  /// 聚合源渲染渐变圆，其余渲染品牌色底 + 名称首字。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isAll = code == 'all' || code == 'agg';
    final name = SourceChip.nameOf(code);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: isAll
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.colors.accent, tokens.colors.accent],
              )
            : null,
        color: isAll
            ? null
            : SourceChip.brandColorOf(code, fallback: tokens.colors.accent),
      ),
      alignment: Alignment.center,
      child: Text(
        isAll ? '聚' : name.characters.first,
        style: TextStyle(
          fontSize: size * 0.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }
}

/// 搜索框内联的源选择器:无独立底色与边框,Logo + 名称 + 下拉箭头
/// 直接裸排在搜索框内,右侧由调用方接 1px 分隔线,与搜索框融为一体。
class InlineSourceSelector extends StatelessWidget {
  /// 创建内联源选择器。
  const InlineSourceSelector({
    super.key,
    required this.value,
    required this.onTap,
  });

  /// 当前选中的平台代码。
  final String value;
  /// 点击选择回调。
  final VoidCallback onTap;

  /// 渲染 Logo + 名称 + 下拉箭头的可点击行。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SourceLogo(code: value, size: 18),
            const SizedBox(width: 6),
            Text(
              SourceChip.nameOf(value),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tokens.colors.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down,
              size: 14,
              color: tokens.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 搜索框内、源选择器与输入区之间的细分隔线。
class SourceSelectorDivider extends StatelessWidget {
  /// 创建源选择器分隔线。
  const SourceSelectorDivider({super.key});

  /// 渲染 1px 宽的高对比度发丝分隔线。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    return Container(
      width: 1,
      height: 16,
      color: isDark
          ? Colors.white.withValues(alpha: 0.16)
          : Colors.black.withValues(alpha: 0.12),
    );
  }
}

/// 胶囊样式的音源选择入口：Logo + 平台名 + 下拉箭头。
class SourceChip extends StatelessWidget {
  /// 创建音源胶囊。
  const SourceChip({super.key, required this.value, required this.onTap});

  /// 当前选中的平台代码。
  final String value;
  /// 点击选择回调。
  final VoidCallback onTap;

  /// 各平台的品牌底色。
  static const _brandColors = {
    'kw': Color(0xFFFFD100),
    'kg': Color(0xFF2E6BE6),
    'tx': Color(0xFF31C27C),
    'wy': Color(0xFFEC4141),
    'mg': Color(0xFFE60026),
    'qs': Color(0xFF00D1B2),
  };

  /// 获取平台品牌色，未知平台回落到 [fallback]。
  static Color brandColorOf(String code, {required Color fallback}) =>
      _brandColors[code] ?? fallback;

  /// 平台代码转中文显示名，未知代码原样返回。
  static String nameOf(String code) {
    return switch (code) {
      'all' || 'agg' => '聚合',
      'kw' => '酷我',
      'kg' => '酷狗',
      'tx' => 'QQ',
      'wy' => '网易',
      'mg' => '咪咕',
      'qs' => '汽水',
      'demo' => '演示',
      _ => code,
    };
  }

  /// 渲染带液态玻璃边缘高光与折射的胶囊选择入口。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final name = nameOf(value);
    return GestureDetector(
      onTap: onTap,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.light,
        isPill: true,
        interactiveTouch: true,
        padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SourceLogo(code: value, size: 15),
            const SizedBox(width: 5),
            Text(
              name,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: tokens.colors.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down,
              size: 9,
              color: tokens.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 封面/海报卡片上的平台来源角标：深色半透明磨砂胶囊 + 品牌色光点 + 高对比度名称。
class SourceOverlayBadge extends StatelessWidget {
  /// 创建封面叠加态平台角标。
  const SourceOverlayBadge({
    super.key,
    required this.code,
    this.subtle = false,
  });

  /// 平台代码（如 kw/kg/tx/wy/mg/qs）。
  final String code;

  /// 为已有深色渐变底的海报卡片（如排行榜）启用更轻透的底色。
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final brandColor = SourceChip.brandColorOf(
      code,
      fallback: tokens.colors.accent,
    );
    final label = SourceChip.nameOf(code);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: subtle
            ? Colors.black.withValues(alpha: 0.28)
            : const Color(0xA812141A),
        borderRadius: tokens.shape.rPill,
        border: Border.all(
          color: Colors.white.withValues(alpha: subtle ? 0.22 : 0.24),
          width: 0.75,
        ),
        boxShadow: subtle
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.space.xs + 3,
          tokens.space.xxs + 1,
          tokens.space.sm,
          tokens.space.xxs + 1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: brandColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: brandColor.withValues(alpha: 0.65),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.space.xs + 1),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.35),
                style: tokens.typo.label.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  height: 1.2,
                  color: tokens.colors.textOnAccent.withValues(alpha: 0.96),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
