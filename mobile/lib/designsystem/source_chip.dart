import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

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
      'all' => '聚合',
      'kw' => '酷我',
      'kg' => '酷狗',
      'tx' => 'QQ',
      'wy' => '网易',
      'mg' => '咪咕',
      _ => code,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isAll = value == 'all';
    final name = nameOf(value);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
        decoration: BoxDecoration(
          color: ext.surfaceVariant,
          borderRadius: NoraRadii.full,
          border: Border.all(color: ext.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isAll
                    ? LinearGradient(colors: [ext.accent, ext.accentSecondary])
                    : null,
                color: isAll ? null : (_brandColors[value] ?? ext.accent),
              ),
              alignment: Alignment.center,
              child: Text(
                isAll ? '聚' : name.characters.first,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              name,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ext.textPrimary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down,
              size: 9,
              color: ext.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
