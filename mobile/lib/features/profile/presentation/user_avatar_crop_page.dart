import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/profile/application/user_avatar_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

Future<Uint8List?> showUserAvatarCropPage(
  BuildContext context,
  Uint8List original,
) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<Uint8List>(
    fullscreenDialog: true,
    builder: (_) => _UserAvatarCropPage(original: original),
  ),
);

class _UserAvatarCropPage extends StatefulWidget {
  const _UserAvatarCropPage({required this.original});

  final Uint8List original;

  @override
  State<_UserAvatarCropPage> createState() => _UserAvatarCropPageState();
}

class _UserAvatarCropPageState extends State<_UserAvatarCropPage> {
  static const _maxZoom = 6.0;
  static const _maxPreviewWidth = 480.0;
  static const _maxControlsWidth = 320.0;
  static final _directions = {
    LogicalKeyboardKey.arrowLeft: ('左', const Offset(-1, 0)),
    LogicalKeyboardKey.arrowRight: ('右', const Offset(1, 0)),
    LogicalKeyboardKey.arrowUp: ('上', const Offset(0, -1)),
    LogicalKeyboardKey.arrowDown: ('下', const Offset(0, 1)),
  };
  ui.Image? _image;
  Offset _center = Offset.zero;
  double _zoom = 1;
  double _gestureScale = 1;
  bool _previewFocused = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final image = await decodeUserAvatarImage(widget.original);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _center = Offset(image.width / 2, image.height / 2);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '无法打开所选图片，请换一张图片');
    }
  }

  double _cropSide(ui.Image image, double zoom) =>
      math.min(image.width, image.height) / zoom;

  void _setSelection(ui.Image image, Offset center, double zoom) {
    final half = _cropSide(image, zoom) / 2;
    setState(() {
      _center = Offset(
        center.dx.clamp(half, image.width - half),
        center.dy.clamp(half, image.height - half),
      );
      _zoom = zoom;
    });
  }

  void _moveImage(ui.Image image, Offset direction) {
    if (_saving) return;
    _setSelection(
      image,
      _center - direction * (_cropSide(image, _zoom) / 10),
      _zoom,
    );
  }

  void _scaleImage(ui.Image image, ScaleUpdateDetails details, Rect frame) {
    if (_saving || details.scale <= 0) return;
    final zoom = (_zoom * details.scale / _gestureScale).clamp(1.0, _maxZoom);
    _gestureScale = details.scale;
    final focal = details.localFocalPoint - frame.center;
    final previousFocal = focal - details.focalPointDelta;
    final center =
        _center +
        previousFocal * (_cropSide(image, _zoom) / frame.width) -
        focal * (_cropSide(image, zoom) / frame.width);
    _setSelection(image, center, zoom);
  }

  Future<void> _confirm(ui.Image image) async {
    if (_saving) return;
    final crop = Rect.fromCenter(
      center: _center,
      width: _cropSide(image, _zoom),
      height: _cropSide(image, _zoom),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final source = image.clone();
    try {
      final bytes = await encodeUserAvatarCrop(source, crop);
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop(bytes);
        return;
      }
      if (mounted) setState(() => _saving = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '裁剪失败，请重试';
        });
      }
    } finally {
      source.dispose();
    }
  }

  Widget _buildPreview(BuildContext context, ui.Image image) {
    final tokens = NoraTokens.of(context);
    final crop = Rect.fromCenter(
      center: _center,
      width: _cropSide(image, _zoom),
      height: _cropSide(image, _zoom),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final side = math.max(1.0, size.shortestSide - 2 * tokens.space.lg);
        final frame = Rect.fromCenter(
          center: size.center(Offset.zero),
          width: side,
          height: side,
        );
        return Semantics(
          label: '圆形头像预览',
          customSemanticsActions: {
            if (!_saving)
              for (final (direction, offset) in _directions.values)
                CustomSemanticsAction(label: '向$direction移动图片'): () =>
                    _moveImage(image, offset),
          },
          child: CallbackShortcuts(
            bindings: {
              for (final MapEntry(key: key, value: (_, offset))
                  in _directions.entries)
                SingleActivator(key): () => _moveImage(image, offset),
            },
            child: Focus(
              onFocusChange: (value) => setState(() => _previewFocused = value),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onScaleStart: _saving ? null : (_) => _gestureScale = 1,
                onScaleUpdate: _saving
                    ? null
                    : (details) => _scaleImage(image, details, frame),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: tokens.shape.rLg,
                    border: _previewFocused
                        ? Border.all(
                            color: tokens.colors.accent,
                            width: tokens.space.xxs,
                          )
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: tokens.shape.rLg,
                    child: CustomPaint(
                      foregroundPainter: _AvatarCropPainter(
                        image: image,
                        crop: crop,
                        frame: frame,
                        scrim: tokens.colors.scrim,
                        outline: tokens.colors.textOnAccent,
                        outlineWidth: tokens.space.xxs,
                      ),
                      child: ColoredBox(color: tokens.colors.surfaceSunken),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildControls(BuildContext context, ui.Image image) {
    final tokens = NoraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space.sm,
      children: [
        Text(
          '拖动或缩放图片来调整头像。确认后，原图会用作资料页头图。',
          style: tokens.typo.body.copyWith(color: tokens.colors.textSecondary),
        ),
        Row(
          spacing: tokens.space.sm,
          children: [
            Expanded(
              child: Semantics(
                label: '缩放头像',
                child: Slider(
                  min: 1,
                  max: _maxZoom,
                  value: _zoom,
                  activeColor: tokens.colors.accent,
                  semanticFormatterCallback: (value) =>
                      '${(value * 100).round()}%',
                  onChanged: _saving
                      ? null
                      : (zoom) => _setSelection(image, _center, zoom),
                ),
              ),
            ),
            TextButton(
              onPressed: _saving
                  ? null
                  : () => _setSelection(
                      image,
                      Offset(image.width / 2, image.height / 2),
                      1,
                    ),
              style: TextButton.styleFrom(
                minimumSize: Size.square(tokens.heights.touchTarget),
              ),
              child: const Text('重置'),
            ),
          ],
        ),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: tokens.typo.body.copyWith(color: tokens.colors.danger),
            ),
          ),
        NoraPrimaryButton(
          label: _saving ? '正在裁剪…' : '确认上传',
          fullWidth: true,
          loading: _saving,
          onPressed: _saving ? null : () => _confirm(image),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final image = _image;
    final space = tokens.space;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: tokens.colors.canvas,
        appBar: AppBar(
          backgroundColor: tokens.colors.canvas,
          foregroundColor: tokens.colors.textPrimary,
          title: Text('裁剪头像', style: tokens.typo.title),
          leading: IconButton(
            tooltip: '取消裁剪',
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              space.pageH,
              space.sm,
              space.pageH,
              space.lg,
            ),
            child: image == null
                ? Center(
                    child: _error == null
                        ? const CircularProgressIndicator(
                            semanticsLabel: '正在读取图片',
                          )
                        : Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: tokens.typo.body.copyWith(
                              color: tokens.colors.danger,
                            ),
                          ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final wide =
                          constraints.maxWidth >=
                              _maxControlsWidth +
                                  2 * tokens.heights.touchTarget &&
                          constraints.maxWidth > constraints.maxHeight;
                      final controlsWidth = math.min(
                        _maxControlsWidth,
                        constraints.maxWidth * 0.5,
                      );
                      final preview = Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: _buildPreview(context, image),
                        ),
                      );
                      final controls = SingleChildScrollView(
                        primary: false,
                        child: _buildControls(context, image),
                      );
                      return Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: wide
                                ? _maxPreviewWidth + space.xxl + controlsWidth
                                : _maxPreviewWidth,
                          ),
                          child: wide
                              ? Row(
                                  spacing: space.xxl,
                                  children: [
                                    Expanded(child: preview),
                                    SizedBox(
                                      width: controlsWidth,
                                      child: controls,
                                    ),
                                  ],
                                )
                              : Column(
                                  spacing: space.lg,
                                  children: [
                                    Expanded(child: preview),
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight: constraints.maxHeight * 0.55,
                                      ),
                                      child: controls,
                                    ),
                                  ],
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _AvatarCropPainter extends CustomPainter {
  const _AvatarCropPainter({
    required this.image,
    required this.crop,
    required this.frame,
    required this.scrim,
    required this.outline,
    required this.outlineWidth,
  });

  final ui.Image image;
  final Rect crop;
  final Rect frame;
  final Color scrim;
  final Color outline;
  final double outlineWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final scale = frame.width / crop.width;
    canvas.drawImageRect(
      image,
      Offset.zero & imageSize,
      (frame.center - crop.center * scale) & (imageSize * scale),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(frame);
    canvas.drawPath(mask, Paint()..color = scrim);
    canvas.drawOval(
      frame,
      Paint()
        ..color = outline
        ..strokeWidth = outlineWidth
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AvatarCropPainter oldDelegate) =>
      image != oldDelegate.image ||
      crop != oldDelegate.crop ||
      frame != oldDelegate.frame ||
      scrim != oldDelegate.scrim ||
      outline != oldDelegate.outline ||
      outlineWidth != oldDelegate.outlineWidth;
}
