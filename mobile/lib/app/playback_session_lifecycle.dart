import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/// 冷启动恢复一次，后台落盘；回到前台只重试备份，不触发自动播放。
class PlaybackSessionLifecycle extends ConsumerStatefulWidget {
  const PlaybackSessionLifecycle({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PlaybackSessionLifecycle> createState() =>
      _PlaybackSessionLifecycleState();
}

class _PlaybackSessionLifecycleState
    extends ConsumerState<PlaybackSessionLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _initializeForeground();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _initializeForeground();
      ref.read(playbackSessionBackupProvider).schedule();
      return;
    }
    ref.read(playerProvider.notifier).savePlaybackSession();
    final logger = ref.read(appLoggerProvider);
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(
        ref
            .read(listeningHistoryProvider.notifier)
            .flush()
            .catchError(
              (Object error) => logger.record('listening.save', error),
            ),
      );
    }
    unawaited(
      ref
          .read(playbackSessionStoreProvider)
          .flush()
          .catchError((Object error) => logger.record('playback.save', error)),
    );
    unawaited(
      ref
          .read(playbackSessionBackupProvider)
          .synchronize()
          .catchError(
            (Object error) => logger.record('playback.backup', error),
          ),
    );
  }

  bool _foregroundInitialized = false;

  void _initializeForeground() {
    if (_foregroundInitialized) return;
    _foregroundInitialized = true;
    unawaited(
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
      ),
    );
    unawaited(ref.read(playerProvider.notifier).initializePlaybackSession());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
