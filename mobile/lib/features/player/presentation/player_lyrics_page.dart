import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_status.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class PlayerLyricsPage extends ConsumerStatefulWidget {
  const PlayerLyricsPage({super.key});

  @override
  ConsumerState<PlayerLyricsPage> createState() => _PlayerLyricsPageState();
}

class _PlayerLyricsPageState extends ConsumerState<PlayerLyricsPage> {
  int _fontIndex = 1;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(playerProvider);
    final track = state.currentTrack ?? MockDiscoverData.tracks.first;
    final catalogTrack = state.catalogTrack;
    final lyrics = state.lyrics;
    final progress = state.progress;
    final lines = catalogTrack == null
        ? MockDiscoverData.lyrics
              .map(
                (line) => LyricLine(
                  start: Duration(seconds: line.seconds),
                  text: line.text,
                ),
              )
              .toList()
        : lyrics?.lines ?? const <LyricLine>[];
    final translations = catalogTrack == null
        ? const <LyricLine>[]
        : lyrics?.translatedLines ?? const <LyricLine>[];
    final lyricsStyle = playerTokens.scene.lyrics;
    final fade = lyricsStyle.fadeEdge;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final duration = track.duration.inSeconds;
    void seekTo(Duration position) {
      if (duration <= 0) return;
      ref.read(playerProvider.notifier).seekTo(
        (position.inMilliseconds / track.duration.inMilliseconds)
            .clamp(0.0, 1.0)
            .toDouble(),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: PlayerBackdrop(
              spec: playerTokens.scene.background,
              colors: playerPalette(ref, artwork.image, track.coverGradient),
              overlay: isDark
                  ? [
                      Color(playerTokens.lyricsDarkOverlayStart),
                      Color(playerTokens.lyricsDarkOverlayEnd),
                    ]
                  : [
                      Color(playerTokens.lyricsLightOverlayStart),
                      Color(playerTokens.lyricsLightOverlayEnd),
                    ],
              blur: playerTokens.lyricsBackgroundBlur,
              image: artwork.image,
              fallbackImage: artwork.fallback,
              animate: state.isPlaying && !MediaQuery.disableAnimationsOf(context),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: playerTokens.lyricsTopBarHeight,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _TopButton(
                        icon: Icons.expand_more,
                        onTap: () => routeBack(context, '/player'),
                      ),
                      Text(
                        catalogTrack?.title ?? track.title,
                        style: tokens.typo.body.copyWith(
                          fontSize: playerTokens.lyricsTitleFontSize,
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      _TopButton(
                        icon: Icons.text_fields,
                        onTap: () => setState(
                          () => _fontIndex = (_fontIndex + 1) % 3,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0, fade, 1 - fade, 1],
                    ).createShader(rect),
                    child: state.lyricsLoading
                        ? const Center(child: CircularProgressIndicator())
                        : state.lyricsError != null || lines.isEmpty
                        ? Center(
                            child: PlayerLyricsStatus(
                              message: state.lyricsError ?? '暂无歌词',
                              onRetry: () => ref
                                  .read(playerProvider.notifier)
                                  .retryLyrics(),
                            ),
                          )
                        : CenteredLyrics(
                            lines: lines,
                            translations: translations,
                            style: lyricsStyle,
                            position: Duration(seconds: progress),
                            fontSize: _fontIndex == 0
                                ? playerTokens.lyricsFontSizeSmall
                                : _fontIndex == 1
                                    ? playerTokens.lyricsFontSizeMedium
                                    : playerTokens.lyricsFontSizeLarge,
                            onTap: () => context.go('/player'),
                            onSwipeBack: () => context.go('/player'),
                            onSeek: seekTo,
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
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: playerTokens.lyricsTopButtonSize,
        height: playerTokens.lyricsTopButtonSize,
        margin: EdgeInsets.symmetric(horizontal: playerTokens.lyricsTopButtonMargin),
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.colors.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: playerTokens.lyricsTopButtonIconSize, color: tokens.colors.textPrimary),
      ),
    );
  }
}
