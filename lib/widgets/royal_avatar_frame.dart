import 'package:flutter/material.dart';

/// Reusable royal-metal avatar frame for profiles and live-room seats.
class RoyalAvatarFrame extends StatelessWidget {
  const RoyalAvatarFrame({
    super.key,
    required this.size,
    required this.child,
    this.accent = const Color(0xFFFFC52E),
    this.active = false,
    this.showCrown = true,
  });

  final double size;
  final Widget child;
  final Color accent;
  final bool active;
  final bool showCrown;

  @override
  Widget build(BuildContext context) {
    final total = size + 10;
    return SizedBox(
      width: total,
      height: total,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(total),
            painter: _RoyalFramePainter(accent: accent, active: active),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: ClipOval(child: child),
            ),
          ),
          if (showCrown)
            Positioned(
              top: -1,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 17,
                  height: 13,
                  decoration: BoxDecoration(
                    color: const Color(0xFF170D22),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: accent, width: 1),
                    boxShadow: [
                      BoxShadow(color: accent.withOpacity(.35), blurRadius: 6),
                    ],
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    size: 10,
                    color: accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoyalFramePainter extends CustomPainter {
  const _RoyalFramePainter({required this.accent, required this.active});

  final Color accent;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;
    final outer = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 2.5 : 1.8
      ..shader = SweepGradient(
        colors: [
          const Color(0xFFFFF0B5),
          accent,
          const Color(0xFF8A5415),
          accent,
          const Color(0xFFFFF0B5),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, radius, outer);

    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = accent.withOpacity(.72);
    canvas.drawCircle(center, radius - 3.2, inner);

    final ornament = Paint()
      ..color = accent.withOpacity(.9)
      ..style = PaintingStyle.fill;
    for (var i = 0; i < 8; i++) {
      final angle = i * 3.141592653589793 / 4;
      final point = Offset(
        center.dx + (radius - 1) * _cos(angle),
        center.dy + (radius - 1) * _sin(angle),
      );
      canvas.drawCircle(point, i.isEven ? 1.5 : 1, ornament);
    }

    final bottomGem = Path()
      ..moveTo(center.dx, size.height - 1)
      ..lineTo(center.dx + 3, size.height - 4)
      ..lineTo(center.dx, size.height - 7)
      ..lineTo(center.dx - 3, size.height - 4)
      ..close();
    canvas.drawPath(bottomGem, ornament);
  }

  double _sin(double value) => value == 0 ? 0 : _trig(value, true);
  double _cos(double value) => value == 0 ? 1 : _trig(value, false);

  double _trig(double value, bool sine) {
    // Small fixed set of angles keeps this painter dependency-free.
    const values = [0.0, 0.70710678, 1.0, 0.70710678, 0.0, -0.70710678, -1.0, -0.70710678];
    final index = ((value / (3.141592653589793 / 4)).round()) % 8;
    return sine ? values[index] : values[(index + 2) % 8];
  }

  @override
  bool shouldRepaint(covariant _RoyalFramePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.active != active;
}
