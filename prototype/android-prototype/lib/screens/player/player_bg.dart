import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';

// 进度秒数 → m:ss(原型 fmtDur)
String fmtSecs(num sec) {
  final s = sec.floor();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

// #playerBg / #drvBg:封面放大 blur(70px) saturate(150%) + 暗色渐变遮罩
// [data-theme=light]:blur 64 saturate 160%,遮罩为白色渐变
class PlayerBlurredBg extends StatelessWidget {
  final Song song;
  const PlayerBlurredBg({super.key, required this.song});

  @override
  Widget build(BuildContext context) {
    final asset = coverAssetOf(song);
    Widget img = asset != null
        ? Image.asset(
            asset,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _gradCover(),
          )
        : _gradCover();
    // saturate(150% / 160%)
    final sat = C.isDark ? 1.5 : 1.6;
    img = ColorFiltered(
      colorFilter: ColorFilter.matrix([
        0.213 + 0.787 * sat,
        0.715 - 0.715 * sat,
        0.072 - 0.072 * sat,
        0,
        0,
        0.213 - 0.213 * sat,
        0.715 + 0.285 * sat,
        0.072 - 0.072 * sat,
        0,
        0,
        0.213 - 0.213 * sat,
        0.715 - 0.715 * sat,
        0.072 + 0.928 * sat,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: img,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // ::before:封面放大 + blur(70) + opacity .55(light .6)
        Opacity(
          opacity: C.isDark ? 0.55 : 0.6,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: C.isDark ? 34 : 30,
              sigmaY: C.isDark ? 34 : 30,
            ),
            child: Transform.scale(scale: 1.3, child: img),
          ),
        ),
        // ::after:渐变遮罩
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: C.isDark
                  ? const [Color(0xBD06090E), Color(0xEB06090E)]
                  : const [Color(0x8CF7F6F3), Color(0xDBF7F6F3)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _gradCover() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: song.cover,
        ),
      ),
    );
  }
}
