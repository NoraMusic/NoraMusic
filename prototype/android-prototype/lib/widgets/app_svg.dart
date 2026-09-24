import 'dart:math' as math;

import 'package:flutter/material.dart';

// 迷你 SVG 渲染器:支持原型中用到的子集 ——
// <path d> / <rect> / <circle> / <ellipse> / <line> / <polyline> / <polygon>,
// 属性 fill / stroke / stroke-width / opacity / fill-opacity / stroke-opacity,
// currentColor,viewBox 缩放,path 上的 translate 变换。
// path 命令:M m L l H h V v C c S s Q q T t A a Z z
class AppSvg extends StatelessWidget {
  final String inner; // svg 内部标记(不含 <svg> 标签)
  final double size;
  final double? width;
  final double? height;
  final Color? color; // currentColor
  final String viewBox;
  final bool filled; // 外层 svg fill="currentColor"(否则 stroke)
  final double strokeWidth;

  const AppSvg(
    this.inner, {
    super.key,
    this.size = 24,
    this.width,
    this.height,
    this.color,
    this.viewBox = '0 0 24 24',
    this.filled = false,
    this.strokeWidth = 2,
  });

  @override
  Widget build(BuildContext context) {
    final w = width ?? size, h = height ?? size;
    // 未显式传色时跟随主题图标色(亮/暗主题自适应)
    final resolved = color ?? IconTheme.of(context).color ?? Colors.white;
    return CustomPaint(
      size: Size(w, h),
      painter: _SvgPainter(inner, viewBox, resolved, filled, strokeWidth),
    );
  }
}

class _Parsed {
  final List<_Shape> shapes;
  const _Parsed(this.shapes);
}

class _Shape {
  final Path path;
  final Color? fill; // null = 不填充
  final Color? stroke;
  final double strokeWidth;
  final double opacity;
  _Shape(
    this.path, {
    this.fill,
    this.stroke,
    this.strokeWidth = 2,
    this.opacity = 1,
  });
}

class _SvgPainter extends CustomPainter {
  static final Map<String, _Parsed> _cache = {};
  final String inner;
  final String viewBox;
  final Color currentColor;
  final bool filled;
  final double strokeWidth;

  _SvgPainter(
    this.inner,
    this.viewBox,
    this.currentColor,
    this.filled,
    this.strokeWidth,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final parsed = _cache.putIfAbsent(
      '$inner|$currentColor|$filled|$strokeWidth',
      () => _parse(inner, currentColor, filled, strokeWidth),
    );
    final vb = viewBox.split(RegExp(r'[\s,]+')).map(double.parse).toList();
    final sx = size.width / vb[2], sy = size.height / vb[3];
    canvas.save();
    canvas.translate(-vb[0] * sx, -vb[1] * sy);
    canvas.scale(sx, sy);
    for (final sh in parsed.shapes) {
      if (sh.fill != null) {
        canvas.drawPath(
          sh.path,
          Paint()
            ..color = sh.fill!.withValues(alpha: sh.fill!.a * sh.opacity)
            ..style = PaintingStyle.fill,
        );
      }
      if (sh.stroke != null && sh.strokeWidth > 0) {
        canvas.drawPath(
          sh.path,
          Paint()
            ..color = sh.stroke!.withValues(alpha: sh.stroke!.a * sh.opacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = sh.strokeWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SvgPainter old) =>
      old.inner != inner ||
      old.currentColor != currentColor ||
      old.filled != filled;
}

_Parsed _parse(
  String inner,
  Color currentColor,
  bool filled,
  double defaultSw,
) {
  final shapes = <_Shape>[];
  final tagRe = RegExp(
    r'<(path|rect|circle|ellipse|line|polyline|polygon)\b([^>/]*)(?:/>|>(.*?)</\1>)',
    dotAll: true,
  );
  for (final m in tagRe.allMatches(inner)) {
    final tag = m[1]!;
    final attrs = _attrs(m[2]!);
    Path path;
    switch (tag) {
      case 'path':
        path = _PathParser(attrs['d'] ?? '').parse();
        final tr = attrs['transform'];
        if (tr != null) {
          final tm = RegExp(r'translate\(([-\d.\s,]+)\)').firstMatch(tr);
          if (tm != null) {
            final nums = tm[1]!
                .trim()
                .split(RegExp(r'[\s,]+'))
                .map(double.parse)
                .toList();
            path = path.shift(Offset(nums[0], nums.length > 1 ? nums[1] : 0));
          }
        }
      case 'rect':
        final x = _num(attrs['x']), y = _num(attrs['y']);
        final w = _num(attrs['width']), h = _num(attrs['height']);
        final rx = _num(attrs['rx']);
        path = rx > 0
            ? (Path()..addRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(x, y, w, h),
                  Radius.circular(rx),
                ),
              ))
            : (Path()..addRect(Rect.fromLTWH(x, y, w, h)));
      case 'circle':
        path = Path()
          ..addOval(
            Rect.fromCircle(
              center: Offset(_num(attrs['cx']), _num(attrs['cy'])),
              radius: _num(attrs['r']),
            ),
          );
      case 'ellipse':
        final cx = _num(attrs['cx']), cy = _num(attrs['cy']);
        path = Path()
          ..addOval(
            Rect.fromCenter(
              center: Offset(cx, cy),
              width: 2 * _num(attrs['rx']),
              height: 2 * _num(attrs['ry']),
            ),
          );
      case 'line':
        path = Path()
          ..moveTo(_num(attrs['x1']), _num(attrs['y1']))
          ..lineTo(_num(attrs['x2']), _num(attrs['y2']));
      case 'polyline':
      case 'polygon':
        final pts = (attrs['points'] ?? '')
            .trim()
            .split(RegExp(r'[\s,]+'))
            .map(double.parse)
            .toList();
        path = Path();
        for (var i = 0; i + 1 < pts.length; i += 2) {
          if (i == 0) {
            path.moveTo(pts[i], pts[i + 1]);
          } else {
            path.lineTo(pts[i], pts[i + 1]);
          }
        }
        if (tag == 'polygon') path.close();
      default:
        path = Path();
    }
    final opacity = _num(attrs['opacity'], 1);
    final fillAttr = attrs['fill'];
    final strokeAttr = attrs['stroke'];
    Color? fill;
    Color? stroke;
    if (fillAttr == 'none') {
      fill = null;
    } else if (fillAttr != null) {
      fill = fillAttr == 'currentColor' ? currentColor : _cssColor(fillAttr);
      final fo = _num(attrs['fill-opacity'], 1);
      if (fo < 1) fill = fill.withValues(alpha: fill.a * fo);
    } else if (filled) {
      fill = currentColor;
    }
    if (strokeAttr != null && strokeAttr != 'none') {
      stroke = strokeAttr == 'currentColor'
          ? currentColor
          : _cssColor(strokeAttr);
      final so = _num(attrs['stroke-opacity'], 1);
      if (so < 1) stroke = stroke.withValues(alpha: stroke.a * so);
    } else if (!filled && fillAttr == null) {
      stroke = currentColor;
    }
    final sw = _num(attrs['stroke-width'], defaultSw);
    shapes.add(
      _Shape(
        path,
        fill: fill,
        stroke: stroke,
        strokeWidth: sw,
        opacity: opacity,
      ),
    );
  }
  return _Parsed(shapes);
}

Map<String, String> _attrs(String s) {
  final out = <String, String>{};
  for (final m in RegExp(r'([\w-]+)="([^"]*)"').allMatches(s)) {
    out[m[1]!] = m[2]!;
  }
  return out;
}

double _num(String? s, [double d = 0]) =>
    s == null ? d : (double.tryParse(s) ?? d);

Color _cssColor(String s) {
  var h = s.replaceAll('#', '');
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) h = 'FF$h';
  return Color(int.parse(h, radix: 16));
}

class _PathParser {
  final String d;
  int _i = 0;
  _PathParser(this.d);

  Path parse() {
    final path = Path();
    double cx = 0, cy = 0, sx = 0, sy = 0;
    double pcx = 0, pcy = 0; // 上一个三次贝塞尔控制点
    double pqx = 0, pqy = 0; // 上一个二次贝塞尔控制点
    String cmd = '';
    while (_i < d.length) {
      _skipSep();
      if (_i >= d.length) break;
      final ch = d[_i];
      if (_isCmd(ch)) {
        cmd = ch;
        _i++;
      } else if (cmd.isEmpty) {
        break;
      }
      switch (cmd) {
        case 'M':
          cx = _read();
          cy = _read();
          path.moveTo(cx, cy);
          sx = cx;
          sy = cy;
          cmd = 'L';
        case 'm':
          cx += _read();
          cy += _read();
          path.moveTo(cx, cy);
          sx = cx;
          sy = cy;
          cmd = 'l';
        case 'L':
          cx = _read();
          cy = _read();
          path.lineTo(cx, cy);
        case 'l':
          cx += _read();
          cy += _read();
          path.lineTo(cx, cy);
        case 'H':
          cx = _read();
          path.lineTo(cx, cy);
        case 'h':
          cx += _read();
          path.lineTo(cx, cy);
        case 'V':
          cy = _read();
          path.lineTo(cx, cy);
        case 'v':
          cy += _read();
          path.lineTo(cx, cy);
        case 'C':
          final x1 = _read(),
              y1 = _read(),
              x2 = _read(),
              y2 = _read(),
              x = _read(),
              y = _read();
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 'c':
          final x1 = cx + _read(),
              y1 = cy + _read(),
              x2 = cx + _read(),
              y2 = cy + _read();
          final x = cx + _read(), y = cy + _read();
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 'S':
          final x2 = _read(), y2 = _read(), x = _read(), y = _read();
          final x1 = 2 * cx - pcx, y1 = 2 * cy - pcy;
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 's':
          final x1 = 2 * cx - pcx, y1 = 2 * cy - pcy;
          final x2 = cx + _read(), y2 = cy + _read();
          final x = cx + _read(), y = cy + _read();
          path.cubicTo(x1, y1, x2, y2, x, y);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 'Q':
          final x1 = _read(), y1 = _read(), x = _read(), y = _read();
          path.quadraticBezierTo(x1, y1, x, y);
          pqx = x1;
          pqy = y1;
          cx = x;
          cy = y;
        case 'q':
          final x1 = cx + _read(), y1 = cy + _read();
          final x = cx + _read(), y = cy + _read();
          path.quadraticBezierTo(x1, y1, x, y);
          pqx = x1;
          pqy = y1;
          cx = x;
          cy = y;
        case 'T':
          final x = _read(), y = _read();
          final x1 = 2 * cx - pqx, y1 = 2 * cy - pqy;
          path.quadraticBezierTo(x1, y1, x, y);
          pqx = x1;
          pqy = y1;
          cx = x;
          cy = y;
        case 't':
          final x1 = 2 * cx - pqx, y1 = 2 * cy - pqy;
          cx += _read();
          cy += _read();
          path.quadraticBezierTo(x1, y1, cx, cy);
          pqx = x1;
          pqy = y1;
        case 'A':
          final rx = _read(),
              ry = _read(),
              rot = _read(),
              laf = _read(),
              sf = _read(),
              x = _read(),
              y = _read();
          _arc(path, cx, cy, rx, ry, rot, laf.toInt(), sf.toInt(), x, y);
          cx = x;
          cy = y;
        case 'a':
          final rx = _read(),
              ry = _read(),
              rot = _read(),
              laf = _read(),
              sf = _read();
          final dx = _read(), dy = _read();
          _arc(
            path,
            cx,
            cy,
            rx,
            ry,
            rot,
            laf.toInt(),
            sf.toInt(),
            cx + dx,
            cy + dy,
          );
          cx += dx;
          cy += dy;
        case 'Z':
        case 'z':
          path.close();
          cx = sx;
          cy = sy;
        default:
          _i++;
      }
    }
    return path;
  }

  bool _isCmd(String ch) => 'MmLlHhVvCcSsQqTtAaZz'.contains(ch);

  void _skipSep() {
    while (_i < d.length &&
        (d[_i] == ' ' || d[_i] == ',' || d[_i] == '\n' || d[_i] == '\t')) {
      _i++;
    }
  }

  double _read() {
    _skipSep();
    final start = _i;
    if (_i < d.length && (d[_i] == '-' || d[_i] == '+')) _i++;
    var dots = 0;
    while (_i < d.length) {
      final ch = d[_i];
      if (ch == '.') {
        dots++;
        if (dots > 1) break;
        _i++;
      } else if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        _i++;
      } else if ((ch == 'e' || ch == 'E') && _i + 1 < d.length) {
        _i++;
        if (d[_i] == '-' || d[_i] == '+') _i++;
      } else {
        break;
      }
    }
    return double.tryParse(d.substring(start, _i)) ?? 0;
  }

  void _arc(
    Path path,
    double x1,
    double y1,
    double rx,
    double ry,
    double phiDeg,
    int largeArc,
    int sweep,
    double x2,
    double y2,
  ) {
    if (rx == 0 || ry == 0 || (x1 == x2 && y1 == y2)) {
      path.lineTo(x2, y2);
      return;
    }
    final phi = phiDeg * math.pi / 180;
    final cosPhi = math.cos(phi), sinPhi = math.sin(phi);
    final dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
    var x1p = cosPhi * dx + sinPhi * dy;
    var y1p = -sinPhi * dx + cosPhi * dy;
    var rxs = rx * rx, rys = ry * ry;
    final x1ps = x1p * x1p, y1ps = y1p * y1p;
    final lam = x1ps / rxs + y1ps / rys;
    if (lam > 1) {
      final s = math.sqrt(lam);
      rx *= s;
      ry *= s;
      rxs = rx * rx;
      rys = ry * ry;
    }
    var num_ = rxs * rys - rxs * y1ps - rys * x1ps;
    if (num_ < 0) num_ = 0;
    var den = rxs * y1ps + rys * x1ps;
    var co = math.sqrt(num_ / den);
    if (largeArc == sweep) co = -co;
    final cxp = co * rx * y1p / ry;
    final cyp = -co * ry * x1p / rx;
    final cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2;
    final cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2;
    double ang(double ux, double uy, double vx, double vy) {
      final dot = ux * vx + uy * vy;
      final len = math.sqrt(ux * ux + uy * uy) * math.sqrt(vx * vx + vy * vy);
      var a = math.acos((dot / len).clamp(-1.0, 1.0));
      if (ux * vy - uy * vx < 0) a = -a;
      return a;
    }

    final th1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
    var dth = ang(
      (x1p - cxp) / rx,
      (y1p - cyp) / ry,
      (-x1p - cxp) / rx,
      (-y1p - cyp) / ry,
    );
    if (sweep == 0 && dth > 0) dth -= 2 * math.pi;
    if (sweep == 1 && dth < 0) dth += 2 * math.pi;
    final segs = (dth.abs() / (math.pi / 2)).ceil().clamp(1, 8);
    final delta = dth / segs;
    final alpha = 4 / 3 * math.tan(delta / 4);
    double curX = x1, curY = y1;
    for (var i = 0; i < segs; i++) {
      final t1 = th1 + i * delta, t2 = t1 + delta;
      final cosT1 = math.cos(t1), sinT1 = math.sin(t1);
      final cosT2 = math.cos(t2), sinT2 = math.sin(t2);
      Offset pt(double c, double s) => Offset(
        cx + rx * c * cosPhi - ry * s * sinPhi,
        cy + rx * c * sinPhi + ry * s * cosPhi,
      );
      Offset tan(double c, double s) => Offset(
        -rx * s * cosPhi - ry * c * sinPhi,
        -rx * s * sinPhi + ry * c * cosPhi,
      );
      final p1 = pt(cosT1, sinT1), p2 = pt(cosT2, sinT2);
      final d1 = tan(cosT1, sinT1), d2 = tan(cosT2, sinT2);
      curX = p2.dx;
      curY = p2.dy;
      path.cubicTo(
        p1.dx + alpha * d1.dx,
        p1.dy + alpha * d1.dy,
        p2.dx - alpha * d2.dx,
        p2.dy - alpha * d2.dy,
        curX,
        curY,
      );
    }
  }
}
