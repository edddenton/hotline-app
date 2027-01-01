import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'hiatus_text.dart';

/// Cover masthead lockup: neon triangles, sliced sun, Hiatus wordmark.
///
/// The sun is sized to the middle "otli" letters, and the triangles sit
/// around it, matching the magazine cover.
class HotlineLogo extends StatelessWidget {
  const HotlineLogo({super.key, this.height = 36});

  final double height;

  static const _wordEm = 15.4;
  static const _wordEw = 2.112;
  static const _wordEh = 0.983;
  static const _sun = 25.0;
  static const _triW = 33.0;
  static const _triH = 24.0;
  static const _wordTop = 3.15;
  static const _sunTop = 0.35;
  static const _triTop = 0.0;
  static const _pad = 0.7;

  static double get _wordW => _wordEm * _wordEw;
  static double get _wordH => _wordEm * _wordEh;
  static double get _contentW => math.max(_wordW, _triW) + _pad * 2;
  static double get _contentH =>
      math.max(_wordTop + _wordH, _sunTop + _sun * 0.72) - _triTop + _pad * 2;

  static double widthFor(double height) => height * (_contentW / _contentH);

  static double get aspectRatio => _contentW / _contentH;

  @override
  Widget build(BuildContext context) {
    final ready = HiatusFace.cached;
    if (ready != null) {
      return _logo(ready);
    }
    return FutureBuilder<HiatusFace>(
      future: HiatusFace.load(),
      builder: (context, snapshot) {
        final face = snapshot.data;
        if (face == null) {
          return SizedBox(width: widthFor(height), height: height);
        }
        return _logo(face);
      },
    );
  }

  Widget _logo(HiatusFace face) {
    return Semantics(
      label: 'Hotline',
      child: CustomPaint(
        size: Size(widthFor(height), height),
        painter: _MastheadPainter(layout: face.layout('Hotline')),
      ),
    );
  }
}

class _MastheadPainter extends CustomPainter {
  const _MastheadPainter({required this.layout});

  final HiatusLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.height / HotlineLogo._contentH;
    final originY = HotlineLogo._pad - HotlineLogo._triTop;

    _paintMasked(
      canvas,
      Rect.fromLTWH(
        (size.width - HotlineLogo._triW * u) / 2,
        (HotlineLogo._triTop + originY) * u,
        HotlineLogo._triW * u,
        HotlineLogo._triH * u,
      ),
      solid: 0.56,
      fade: 0.64,
      gone: 0.74,
      opacity: 1,
      draw: (canvas, box) => _paintTriangles(canvas, box.size),
    );

    _paintMasked(
      canvas,
      Rect.fromLTWH(
        (size.width - HotlineLogo._sun * u) / 2,
        (HotlineLogo._sunTop + originY) * u,
        HotlineLogo._sun * u,
        HotlineLogo._sun * u,
      ),
      solid: 0.62,
      fade: 0.68,
      gone: 0.74,
      opacity: 0.98,
      draw: (canvas, box) => _paintSun(canvas, box.size),
    );

    final wordWidth = HotlineLogo._wordW * u;
    final wordHeight = HotlineLogo._wordH * u;
    canvas.save();
    canvas.translate(
      (size.width - wordWidth) / 2,
      (HotlineLogo._wordTop + originY) * u,
    );
    _paintWord(canvas, Size(wordWidth, wordHeight));
    canvas.restore();
  }

  void _paintMasked(
    Canvas canvas,
    Rect box, {
    required double solid,
    required double fade,
    required double gone,
    required double opacity,
    required void Function(Canvas canvas, Rect box) draw,
  }) {
    canvas.saveLayer(
      box.inflate(10),
      Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
    );
    canvas.save();
    canvas.translate(box.left, box.top);
    draw(canvas, box);
    canvas.restore();
    canvas.drawRect(
      box.inflate(10),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset(box.left, box.top),
          Offset(box.left, box.bottom),
          const [
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x99FFFFFF),
            Color(0x00FFFFFF),
          ],
          [0, solid, fade, gone],
        ),
    );
    canvas.restore();
  }

  void _paintTriangles(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 320);
    final scale = math.min(size.width / 360, size.height / 320);
    // Keep the neon outlines readable even when the lockup is app-bar sized.
    final minStroke = 2.1 / scale;

    void triangle(List<Offset> points, Color color, double width, double degrees) {
      canvas.save();
      canvas.translate(180, 160);
      canvas.rotate(degrees * math.pi / 180);
      canvas.translate(-180, -160);
      final path = Path()
        ..moveTo(points[0].dx, points[0].dy)
        ..lineTo(points[1].dx, points[1].dy)
        ..lineTo(points[2].dx, points[2].dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(width, minStroke)
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    triangle(
      const [Offset(180, 28), Offset(300, 250), Offset(60, 250)],
      const Color(0xFF3BE6EA),
      1.8,
      -9,
    );
    triangle(
      const [Offset(180, 16), Offset(318, 268), Offset(42, 268)],
      const Color(0xFFFF2E93),
      2.0,
      10,
    );
    triangle(
      const [Offset(180, 52), Offset(278, 236), Offset(82, 236)],
      const Color(0xFFA6F6F7),
      1.5,
      -16,
    );
    canvas.restore();
  }

  void _paintSun(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 200);
    final glow = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.1),
        colors: [Color(0x8CFF4EB0), Color(0x00FF4EB0)],
      ).createShader(const Rect.fromLTWH(4, 4, 192, 192))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawCircle(const Offset(100, 100), 96, glow);

    final sun = Path()
      ..addOval(Rect.fromCircle(center: const Offset(100, 100), radius: 78));
    final cuts = Path()
      ..addRect(const Rect.fromLTWH(0, 100, 200, 3.0))
      ..addRect(const Rect.fromLTWH(0, 110, 200, 3.4))
      ..addRect(const Rect.fromLTWH(0, 121, 200, 4.0))
      ..addRect(const Rect.fromLTWH(0, 133.5, 200, 4.8))
      ..addRect(const Rect.fromLTWH(0, 147.5, 200, 5.8))
      ..addRect(const Rect.fromLTWH(0, 163, 200, 7.0));
    final sliced = Path.combine(PathOperation.difference, sun, cuts);
    canvas.drawPath(
      sliced,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFF8AD8),
            Color(0xFFFF2E93),
            Color(0xFFFF5A4A),
            Color(0xFFFF8A32),
            Color(0xFFFFC14A),
          ],
          stops: [0, 0.28, 0.58, 0.82, 1],
        ).createShader(const Rect.fromLTWH(22, 22, 156, 156)),
    );
    canvas.restore();
  }

  void _paintWord(Canvas canvas, Size size) {
    final sx = size.width / layout.width;
    final sy = size.height / layout.height;
    canvas.save();
    canvas.scale(sx, sy);
    canvas.translate(-layout.minX, -layout.minY);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    for (final glyph in layout.glyphs) {
      if (glyph.d.isEmpty) {
        continue;
      }
      canvas.save();
      canvas.translate(glyph.x, 0);
      canvas.scale(layout.scale, layout.scale);
      canvas.drawPath(parseHiatusPath(glyph.d), paint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MastheadPainter oldDelegate) => false;
}
