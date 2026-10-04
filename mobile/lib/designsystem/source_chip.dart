import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 平台圆形 logo(与原型 srcLogo 一致):聚合为渐变方块格,其余为品牌色+首字。
class SourceLogo extends StatelessWidget {
  const SourceLogo({super.key, required this.code, this.size = 26});

  final String code;
  final double size;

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
            : (SourceChip._brandColors[code] ?? tokens.colors.accent),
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
  const InlineSourceSelector({
    super.key,
    required this.value,
    required this.onTap,
  });

  final String value;
  final VoidCallback onTap;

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
  const SourceSelectorDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(width: 1, height: 18, color: tokens.colors.hairline);
  }
}

class SourceChip extends StatelessWidget {
  const SourceChip({super.key, required this.value, required this.onTap});

  final String value;
  final VoidCallback onTap;

  static const _brandColors = {
    'kw': Color(0xFFFFD100),
    'kg': Color(0xFF2E6BE6),
    'tx': Color(0xFF31C27C),
    'wy': Color(0xFFEC4141),
    'mg': Color(0xFFE60026),
  };

  static String nameOf(String code) {
    return switch (code) {
      'all' || 'agg' => '聚合',
      'kw' => '酷我',
      'kg' => '酷狗',
      'tx' => 'QQ',
      'wy' => '网易',
      'mg' => '咪咕',
      'qs' => '汽水',
      _ => code,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final name = nameOf(value);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
        decoration: BoxDecoration(
          color: tokens.colors.surfaceVariant,
          borderRadius: tokens.shape.rPill,
          border: Border.all(color: tokens.colors.hairline),
        ),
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
