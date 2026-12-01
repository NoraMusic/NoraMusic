import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

typedef IosChromePlayback = ({
  String? trackId,
  int positionMs,
  int durationMs,
  double rate,
  bool moving,
});

/// Native glass controls render a Flutter snapshot and send user actions back.
class IosChrome extends StatefulWidget {
  const IosChrome({
    super.key,
    required this.data,
    required this.onAction,
    this.artwork,
    this.fallbackArtwork,
    this.playback,
  });

  final Map<String, Object?> data;
  final ValueChanged<String> onAction;
  final ImageProvider? artwork;
  final ImageProvider? fallbackArtwork;
  final IosChromePlayback? playback;

  @override
  State<IosChrome> createState() => _IosChromeState();
}

class _IosChromeState extends State<IosChrome> {
  MethodChannel? _channel;
  Map<String, Object?>? _sent;
  IosChromePlayback? _sentPlayback;
  ImageStream? _artworkStream;
  ImageStreamListener? _artworkListener;
  (ImageProvider?, ImageProvider?, int)? _artworkRequest;
  int _artworkGeneration = 0;
  Uint8List? _artworkBytes;

  Map<String, Object?> _snapshot(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return {
      'dark': tokens.brightness == Brightness.dark,
      'surface': tokens.colors.surface.toARGB32(),
      'radius': tokens.shape.rPill.topLeft.x,
      ...widget.data,
      'frostedGlass': NoraGlassEffectsScope.enabledOf(context),
      if (widget.playback != null) ...{
        'ringWidth': tokens.components.miniPlayer.orbProgressThickness,
        'ringColor': tokens.colors.accent.toARGB32(),
        'ringTrack': tokens.colors.textPrimary
            .withValues(
              alpha: tokens.brightness == Brightness.dark ? 0.12 : 0.07,
            )
            .toARGB32(),
        'spinPeriodMs': tokens.player.scene.cover.spinDuration,
      },
      'artwork': ?_artworkBytes,
    };
  }

  void _resolveArtwork() {
    final fallback = widget.fallbackArtwork;
    final primary = widget.artwork ?? fallback;
    final side = NoraTokens.of(context).components.miniPlayer.coverSize;
    final configuration = createLocalImageConfiguration(context);
    final pixels = (side * (configuration.devicePixelRatio ?? 1)).ceil();
    final request = (primary, fallback, pixels);
    if (_artworkRequest == request) return;
    _artworkRequest = request;
    final generation = ++_artworkGeneration;
    _stopListeningForArtwork();
    _artworkBytes = null;
    if (primary == null) return;

    void listen(ImageProvider provider) {
      final stream = ResizeImage(
        provider,
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ).resolve(configuration);
      final listener = ImageStreamListener(
        (info, _) {
          _stopListeningForArtwork();
          unawaited(_encodeArtwork(info, generation));
        },
        onError: (_, _) {
          _stopListeningForArtwork();
          if (fallback != null && provider != fallback) listen(fallback);
        },
      );
      _artworkStream = stream;
      _artworkListener = listener;
      stream.addListener(listener);
    }

    listen(primary);
  }

  Future<void> _encodeArtwork(ImageInfo info, int generation) async {
    try {
      final data = await info.image.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || generation != _artworkGeneration || data == null) return;
      _artworkBytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      _sendSnapshot();
    } catch (_) {
      // The native bar keeps its placeholder if encoding fails.
    } finally {
      info.dispose();
    }
  }

  void _stopListeningForArtwork() {
    if (_artworkListener case final listener?) {
      _artworkStream?.removeListener(listener);
    }
    _artworkListener = null;
    _artworkStream = null;
  }

  void _sendSnapshot() {
    final channel = _channel;
    if (channel == null) return;
    final next = _snapshot(context);
    if (mapEquals(next, _sent)) return;
    _sent = next;
    unawaited(
      channel
          .invokeMethod<void>('update', next)
          .onError<PlatformException>((_, _) {}),
    );
  }

  void _sendPlayback() {
    final channel = _channel;
    final playback = widget.playback;
    if (channel == null || playback == null || playback == _sentPlayback) {
      return;
    }
    _sentPlayback = playback;
    // Position ticks update the progress layer without resending the cover PNG.
    unawaited(
      channel
          .invokeMethod<void>('playback', {
            'trackId': playback.trackId,
            'positionMs': playback.positionMs,
            'durationMs': playback.durationMs,
            'rate': playback.rate,
            'moving': playback.moving,
          })
          .onError<PlatformException>((_, _) {}),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveArtwork();
    _sendSnapshot();
  }

  @override
  void didUpdateWidget(covariant IosChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolveArtwork();
    _sendSnapshot();
    _sendPlayback();
  }

  @override
  void dispose() {
    _stopListeningForArtwork();
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: 'noramusic/ios_chrome',
    creationParamsCodec: const StandardMessageCodec(),
    creationParams: _snapshot(context),
    onPlatformViewCreated: (id) {
      if (!mounted) return;
      _channel = MethodChannel('noramusic/ios_chrome/$id')
        ..setMethodCallHandler((call) async {
          if (mounted && call.method == 'action' && call.arguments is String) {
            widget.onAction(call.arguments as String);
          }
        });
      _sendSnapshot();
      _sendPlayback();
    },
  );
}
