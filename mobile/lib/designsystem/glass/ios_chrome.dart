import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Native glass controls render a Flutter snapshot and send user actions back.
class IosChrome extends StatefulWidget {
  const IosChrome({super.key, required this.data, required this.onAction});

  final Map<String, Object?> data;
  final ValueChanged<String> onAction;

  @override
  State<IosChrome> createState() => _IosChromeState();
}

class _IosChromeState extends State<IosChrome> {
  MethodChannel? _channel;
  Map<String, Object?>? _sent;

  Map<String, Object?> _snapshot(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return {
      'dark': tokens.brightness == Brightness.dark,
      'surface': tokens.colors.surface.toARGB32(),
      'radius': tokens.shape.rPill.topLeft.x,
      ...widget.data,
    };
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sendSnapshot();
  }

  @override
  void didUpdateWidget(covariant IosChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sendSnapshot();
  }

  @override
  void dispose() {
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
    },
  );
}
