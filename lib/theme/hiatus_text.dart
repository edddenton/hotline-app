import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Hiatus display text drawn from the kit glyph outlines.
class HiatusText extends StatelessWidget {
  const HiatusText(
    this.text, {
    super.key,
    this.height = 28,
    this.color = Colors.white,
    this.align = TextAlign.center,
  });

  final String text;
  final double height;
  final Color color;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final ready = HiatusFace.cached;
    if (ready != null) {
      return _paint(ready);
    }
    return FutureBuilder<HiatusFace>(
      future: HiatusFace.load(),
      builder: (context, snapshot) {
        final face = snapshot.data;
        if (face == null) {
          return SizedBox(height: height);
        }
        return _paint(face);
      },
    );
  }

  Widget _paint(HiatusFace face) {
    final layout = face.layout(text);
    final width = height * (layout.width / layout.height);
    return Semantics(
      label: text,
      child: CustomPaint(
        size: Size(width, height),
        painter: _HiatusPainter(layout: layout, color: color),
      ),
    );
  }
}

class HotlineLogo extends StatelessWidget {
  const HotlineLogo({super.key, this.height = 28});

  final double height;

  @override
  Widget build(BuildContext context) {
    return HiatusText('Hotline', height: height);
  }
}

class HiatusFace {
  HiatusFace(this._data);

  final Map<String, dynamic> _data;
  static Future<HiatusFace>? _loading;
  static HiatusFace? cached;

  static Future<HiatusFace> load() {
    return _loading ??= () async {
      final raw = await rootBundle.loadString('assets/hotline/hiatus-glyphs.json');
      cached = HiatusFace(jsonDecode(raw) as Map<String, dynamic>);
      return cached!;
    }();
  }

  HiatusLayout layout(String text) {
    final upm = (_data['upm'] as num).toDouble();
    final scale = 1000 / upm;
    final glyphs = _data['glyphs'] as Map<String, dynamic>;
    final cmap = _data['cmap'] as Map<String, dynamic>;
    final kern = _data['kern'] as Map<String, dynamic>;
    final placed = <PlacedGlyph>[];
    var x = 0.0;
    final chars = text.split('');
    for (var i = 0; i < chars.length; i++) {
      final name = cmap[chars[i]] as String?;
      final glyph = name == null ? null : glyphs[name] as Map<String, dynamic>?;
      if (glyph == null) {
        continue;
      }
      placed.add(PlacedGlyph(glyph['d'] as String? ?? '', x * scale));
      var advance = (glyph['adv'] as num).toDouble();
      if (i + 1 < chars.length) {
        final next = cmap[chars[i + 1]] as String?;
        final pairs = name == null ? null : kern[name];
        if (next != null && pairs is Map && pairs[next] is num) {
          advance += (pairs[next] as num).toDouble();
        }
      }
      x += advance;
    }
    var minX = 0.0;
    var minY = 0.0;
    var maxX = x * scale;
    var maxY = 1000.0;
    var first = true;
    var glyphIndex = 0;
    for (var i = 0; i < chars.length; i++) {
      final name = cmap[chars[i]] as String?;
      final glyph = name == null ? null : glyphs[name] as Map<String, dynamic>?;
      if (glyph == null) {
        continue;
      }
      final item = placed[glyphIndex++];
      final bb = glyph['bb'];
      if (bb is! List || bb.length < 4) {
        continue;
      }
      final left = item.x + (bb[0] as num).toDouble() * scale;
      final right = item.x + (bb[2] as num).toDouble() * scale;
      final top = -(bb[3] as num).toDouble() * scale;
      final bottom = -(bb[1] as num).toDouble() * scale;
      if (first) {
        minX = left;
        maxX = right;
        minY = top;
        maxY = bottom;
        first = false;
      } else {
        if (left < minX) minX = left;
        if (right > maxX) maxX = right;
        if (top < minY) minY = top;
        if (bottom > maxY) maxY = bottom;
      }
    }
    const pad = 12.0;
    return HiatusLayout(
      glyphs: placed,
      minX: minX - pad,
      minY: minY - pad,
      width: (maxX - minX) + pad * 2,
      height: (maxY - minY) + pad * 2,
      scale: scale,
    );
  }
}

class HiatusLayout {
  const HiatusLayout({
    required this.glyphs,
    required this.minX,
    required this.minY,
    required this.width,
    required this.height,
    required this.scale,
  });

  final List<PlacedGlyph> glyphs;
  final double minX;
  final double minY;
  final double width;
  final double height;
  final double scale;
}

class PlacedGlyph {
  const PlacedGlyph(this.d, this.x);
  final String d;
  final double x;
}

class _HiatusPainter extends CustomPainter {
  const _HiatusPainter({required this.layout, required this.color});

  final HiatusLayout layout;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / layout.width;
    final sy = size.height / layout.height;
    canvas.save();
    canvas.scale(sx, sy);
    canvas.translate(-layout.minX, -layout.minY);
    final paint = Paint()
      ..color = color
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
  bool shouldRepaint(covariant _HiatusPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.layout != layout;
  }
}

Path parseHiatusPath(String data) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvQqZz]|-?\d*\.?\d+(?:e[-+]?\d+)?')
      .allMatches(data)
      .map((match) => match.group(0)!)
      .toList();
  var i = 0;
  var cx = 0.0;
  var cy = 0.0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final command = tokens[i++];
    switch (command) {
      case 'M':
        cx = next();
        cy = next();
        path.moveTo(cx, cy);
      case 'L':
        cx = next();
        cy = next();
        path.lineTo(cx, cy);
      case 'H':
        cx = next();
        path.lineTo(cx, cy);
      case 'V':
        cy = next();
        path.lineTo(cx, cy);
      case 'Q':
        final x1 = next();
        final y1 = next();
        cx = next();
        cy = next();
        path.quadraticBezierTo(x1, y1, cx, cy);
      case 'Z':
      case 'z':
        path.close();
      default:
        break;
    }
  }
  return path;
}
