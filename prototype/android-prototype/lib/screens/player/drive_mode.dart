import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/icons.dart';
import 'player_bg.dart';

class DriveModeScreen extends StatefulWidget {
  const DriveModeScreen({super.key});

  @override
  State<DriveModeScreen> createState() => _DriveModeScreenState();
}

class _DriveModeScreenState extends State<DriveModeScreen> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = appState.currentSong ?? SONGS.first;
    final playing = appState.playing;
    final dur = s.duration.toDouble();
    final cur = appState.progress;
    final topPad = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        Positioned.fill(child: PlayerBlurredBg(song: s)),
        Padding(
          padding: EdgeInsets.fromLTRB(26, 54 + topPad, 26, 26),
          child: Column(
            children: [
              // 顶行
              SizedBox(
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Pressable(
                      onTap: back,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: C.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: C.surfaceBorder),
                        ),
                        alignment: Alignment.center,
                        child: AppSvg(
                          '<path d="M15 6l-6 6 6 6"/>',
                          size: 18,
                          color: C.text,
                        ),
                      ),
                    ),
                    Text('驾驶模式', style: ts(14, w: FontWeight.w700, ls: 1)),
                    const SizedBox(width: 38),
                  ],
                ),
              ),
              // 主体
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Align(
                      child: Container(
                        decoration: const BoxDecoration(
                          borderRadius: BorderRadius.all(Radius.circular(30)),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 46,
                              offset: Offset(0, 18),
                            ),
                          ],
                        ),
                        child: CoverArt(
                          song: s,
                          size: 148,
                          radius: 30,
                          fontSize: 46,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Align(
                        child: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(23, w: FontWeight.w800),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Align(
                        child: Text(
                          '${s.artist} · ${SRC_NAMES[s.source] ?? s.source}',
                          style: ts(12.5, color: C.text2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 6,
                            child: Stack(
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    color: C.surface2,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                FractionallySizedBox(
                                  widthFactor: dur == 0
                                      ? 0
                                      : (cur / dur).clamp(0.0, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: C.accentGrad,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  fmtSecs(cur),
                                  style: numTs(11, color: C.text2),
                                ),
                                Text(
                                  fmtSecs(dur),
                                  style: numTs(11, color: C.text2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 28),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _DrvBtn(
                            onTap: appState.prev,
                            icon: const AppSvg(
                              '<path d="M8.5 5H6v14h2.5zM19 5.5v13a1 1 0 0 1-1.53.85l-8.97-6.5a1 1 0 0 1 0-1.7L19 5.5z"/>',
                              size: 30,
                              filled: true,
                            ),
                          ),
                          const SizedBox(width: 36),
                          Pressable(
                            onTap: appState.togglePlay,
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                gradient: C.accentGrad,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: C.accent.withValues(alpha: 0.45),
                                    blurRadius: 36,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: AppSvg(
                                '<path d="${playing ? AppIconPaths.pause : AppIconPaths.play}"/>',
                                size: 44,
                                color: Colors.white,
                                filled: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 36),
                          _DrvBtn(
                            onTap: appState.next,
                            icon: const AppSvg(
                              '<path d="M15.5 5H18v14h-2.5zM5 5.5v13a1 1 0 0 0 1.53.85l8.97-6.5a1 1 0 0 0 0-1.7L5 5.5z"/>',
                              size: 30,
                              filled: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: Align(
                        child: Pressable(
                          onTap: appState.cycleMode,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppSvg(
                                AppIconPaths.modeIcons[appState.mode],
                                size: 17,
                                color: C.text2,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                MODE_NAMES[appState.mode],
                                style: ts(12.5, color: C.text2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DrvBtn extends StatelessWidget {
  final Widget icon;
  final VoidCallback onTap;
  const _DrvBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(color: C.surface2, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }
}
