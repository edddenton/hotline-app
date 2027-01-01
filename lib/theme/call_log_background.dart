import 'package:material_ui/material_ui.dart';

/// Magazine Call Log page background: night gradient, violet glow, scan lines, grain.
class CallLogBackground extends StatelessWidget {
  const CallLogBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: _CallLogPainter())),
        const IgnorePointer(
          child: Opacity(
            opacity: 0.28,
            child: Image(
              image: AssetImage('assets/hotline/grain.png'),
              repeat: ImageRepeat.repeat,
              fit: BoxFit.none,
              alignment: Alignment.topLeft,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _CallLogPainter extends CustomPainter {
  const _CallLogPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B0620), Color(0xFF07040F), Color(0xFF050309)],
          stops: [0, 0.52, 1],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -1),
          radius: 0.92,
          colors: const [
            Color(0x70701E96),
            Color(0x33320E54),
            Color(0x00000000),
          ],
          stops: const [0, 0.48, 0.78],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.12),
          radius: 0.7,
          colors: const [Color(0x33FF2E93), Color(0x00000000)],
        ).createShader(rect),
    );
    final scan = Paint()..color = const Color(0x08FFFFFF);
    for (var y = 0.0; y < size.height; y += 4) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), scan);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
