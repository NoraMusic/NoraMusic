import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlayerLyricsPage extends ConsumerStatefulWidget {
  const PlayerLyricsPage({super.key});

  @override
  ConsumerState<PlayerLyricsPage> createState() => _PlayerLyricsPageState();
}

class _PlayerLyricsPageState extends ConsumerState<PlayerLyricsPage> {
  int _fontIndex = 1;
  final _controller = ScrollController();

  static const _fontSizes = [12.0, 15.0, 19.0];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(playerProvider);
    final track = state.currentTrack ?? MockDiscoverData.tracks.first;
    final catalogTrack = state.catalogTrack;
    final lyrics = state.lyrics;
    final progress = state.progress;
    final currentIndex = _currentIndex(progress, lyrics);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: track.coverGradient,
                  ),
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xBD06090E), Color(0xEB06090E)]
                    : const [Color(0x8CF7F6F3), Color(0xDBF7F6F3)],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _TopButton(
                        icon: Icons.expand_more,
                        onTap: () => routeBack(context, '/player'),
                      ),
                      Text(
                        catalogTrack?.title ?? track.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ext.textPrimary,
                        ),
                      ),
                      _TopButton(
                        icon: Icons.text_fields,
                        onTap: () => setState(
                          () =>
                              _fontIndex = (_fontIndex + 1) % _fontSizes.length,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0, 0.16, 0.84, 1],
                    ).createShader(rect),
                    child: ListView.builder(
                      controller: _controller,
                      padding: const EdgeInsets.symmetric(vertical: 46),
                      itemCount:
                          state.lyricsLoading || state.lyricsError != null
                          ? 1
                          : catalogTrack == null
                          ? MockDiscoverData.lyrics.length
                          : lyrics == null || lyrics.lines.isEmpty
                          ? 1
                          : lyrics.lines.length,
                      itemBuilder: (context, i) {
                        if (state.lyricsLoading) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 80),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (state.lyricsError != null) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 80),
                            child: Center(
                              child: Text(
                                state.lyricsError!,
                                style: TextStyle(color: ext.textSecondary),
                              ),
                            ),
                          );
                        }
                        if (catalogTrack != null &&
                            (lyrics == null || lyrics.lines.isEmpty)) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 80),
                            child: Center(
                              child: Text(
                                '暂无歌词',
                                style: TextStyle(color: ext.textSecondary),
                              ),
                            ),
                          );
                        }
                        final cur = i == currentIndex;
                        return AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 350),
                          style: TextStyle(
                            fontSize: cur
                                ? _fontSizes[_fontIndex] + 5
                                : _fontSizes[_fontIndex],
                            fontWeight: cur ? FontWeight.w800 : FontWeight.w400,
                            color: cur
                                ? ext.textPrimary
                                : (isDark
                                      ? const Color(0xFF8A94A6)
                                      : const Color(0xFF4E586A)),
                            height: 1.5,
                            decoration: TextDecoration.none,
                            shadows: cur
                                ? [
                                    Shadow(
                                      color: ext.accent.withValues(alpha: 0.45),
                                      blurRadius: 24,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: Text(
                              catalogTrack == null
                                  ? MockDiscoverData.lyrics[i].text
                                  : lyrics!.lines[i].text,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _currentIndex(int progress, LyricsDocument? lyrics) {
    if (lyrics != null) {
      var idx = 0;
      for (var i = 0; i < lyrics.lines.length; i++) {
        if (lyrics.lines[i].start.inSeconds <= progress) idx = i;
      }
      return idx;
    }
    final mockLyrics = MockDiscoverData.lyrics;
    var idx = 0;
    for (var i = 0; i < mockLyrics.length; i++) {
      if (mockLyrics[i].seconds <= progress) idx = i;
    }
    return idx;
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: ext.surface,
          shape: BoxShape.circle,
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 20, color: ext.textPrimary),
      ),
    );
  }
}
