import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Full-screen royal launch experience matching the Alfredo Chat reference.
class AlfredoSplashScreen extends StatefulWidget {
  const AlfredoSplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<AlfredoSplashScreen> createState() => _AlfredoSplashScreenState();
}

class _AlfredoSplashScreenState extends State<AlfredoSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
    _timer = Timer(const Duration(milliseconds: 2900), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080314),
      body: AnimatedBuilder(
        animation: _glow,
        builder: (context, _) {
          final pulse = .72 + (_glow.value * .28);
          return Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(.02, -.12),
                    radius: 1.05,
                    colors: [
                      Color(0xFF32105F),
                      Color(0xFF16082E),
                      Color(0xFF070310),
                    ],
                    stops: [0, .48, 1],
                  ),
                ),
              ),
              CustomPaint(painter: _RoyalNightPainter(glow: pulse)),
              SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    _Crest(glow: pulse),
                    const SizedBox(height: 24),
                    Text(
                      'Alfredo Chat',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 35,
                        height: 1.12,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFFE5A0),
                        shadows: [
                          Shadow(
                            color: const Color(0xFFFFC85A).withOpacity(.7 * pulse),
                            blurRadius: 24 * pulse,
                          ),
                          const Shadow(color: Color(0xFF5A238F), blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Connect • Chat • Enjoy',
                      style: TextStyle(
                        color: Color(0xFFF4E9FF),
                        fontSize: 14,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(flex: 3),
                    _RoyalPedestal(glow: pulse),
                    const Spacer(flex: 2),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 24),
                      child: _LoadingMark(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Crest extends StatelessWidget {
  const _Crest({required this.glow});
  final double glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 218,
      height: 218,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 194,
            height: 194,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF9B36FF).withOpacity(.42 * glow),
                  blurRadius: 42,
                  spreadRadius: 5,
                ),
              ],
            ),
          ),
          CustomPaint(
            size: const Size(218, 218),
            painter: _CrestOrnamentPainter(),
          ),
          Container(
            width: 144,
            height: 156,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4C1888), Color(0xFF16072E), Color(0xFF080315)],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(72),
                bottom: Radius.circular(46),
              ),
              border: Border.all(color: const Color(0xFFFFD879), width: 3),
              boxShadow: const [
                BoxShadow(color: Color(0xFFB77BFF), blurRadius: 18),
                BoxShadow(color: Color(0xFF12051F), blurRadius: 12, spreadRadius: 4),
              ],
            ),
            child: const Center(
              child: Text(
                'A',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 104,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFFFFD66F),
                  shadows: [
                    Shadow(color: Color(0xFFFFE9A6), blurRadius: 14),
                    Shadow(color: Color(0xFF5C279C), offset: Offset(4, 5), blurRadius: 4),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            child: Icon(
              Icons.workspace_premium_rounded,
              size: 62,
              color: const Color(0xFFFFD36D),
              shadows: [
                Shadow(color: const Color(0xFFFFD36D).withOpacity(.8 * glow), blurRadius: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoyalPedestal extends StatelessWidget {
  const _RoyalPedestal({required this.glow});
  final double glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 116,
      width: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 18,
            width: 276,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              border: Border.all(color: const Color(0xFFFFD56E), width: 2),
              gradient: const LinearGradient(
                colors: [Color(0xFF30105C), Color(0xFF090313), Color(0xFF51217B)],
              ),
              boxShadow: [
                BoxShadow(color: const Color(0xFFFFC857).withOpacity(.45 * glow), blurRadius: 22),
                const BoxShadow(color: Color(0xFF8C36FF), blurRadius: 28),
              ],
            ),
          ),
          Positioned(
            bottom: 18,
            child: Container(
              width: 218,
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: const Color(0xFFFFD36D), width: 1.5),
                gradient: const LinearGradient(
                  colors: [Color(0xFF6E3A9A), Color(0xFF18082D), Color(0xFF4B1D70)],
                ),
                boxShadow: [BoxShadow(color: const Color(0xFF9D45FF).withOpacity(.5 * glow), blurRadius: 18)],
              ),
            ),
          ),
          const Positioned(
            top: 2,
            child: Icon(Icons.workspace_premium, size: 42, color: Color(0xFFFFD36D)),
          ),
        ],
      ),
    );
  }
}

class _LoadingMark extends StatelessWidget {
  const _LoadingMark();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 76,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: const LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0xFF38204F),
              color: Color(0xFFD7A4FF),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'جاري التحميل...',
          style: TextStyle(color: Color(0xFFD8C7EA), fontSize: 12),
        ),
      ],
    );
  }
}

class _RoyalNightPainter extends CustomPainter {
  const _RoyalNightPainter({required this.glow});
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(17);
    final stars = Paint()..color = const Color(0xFFE8C8FF).withOpacity(.65 * glow);
    for (var i = 0; i < 90; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height * .72;
      canvas.drawCircle(Offset(x, y), random.nextDouble() * 1.25 + .25, stars);
    }

    final skyline = Paint()..color = const Color(0xFF110725);
    final lit = Paint()..color = const Color(0xFF6D31A8).withOpacity(.55 * glow);
    final baseY = size.height * .43;
    for (var i = 0; i < 17; i++) {
      final x = i * size.width / 16 - 10;
      final w = 18.0 + (i % 3) * 8;
      final h = 45.0 + ((i * 37) % 75);
      final rect = Rect.fromLTWH(x, baseY - h, w, h);
      canvas.drawRect(rect, skyline);
      final roof = Path()
        ..moveTo(x - 3, baseY - h)
        ..lineTo(x + w / 2, baseY - h - 19)
        ..lineTo(x + w + 3, baseY - h)
        ..close();
      canvas.drawPath(roof, skyline);
      for (var j = 0; j < 2; j++) {
        canvas.drawRect(Rect.fromLTWH(x + 5 + j * 8, baseY - h + 13, 3, 7), lit);
      }
    }

    final lightning = Paint()
      ..color = const Color(0xFF8E43FF).withOpacity(.58 * glow)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final bolt = Path()
      ..moveTo(size.width * .28, size.height * .04)
      ..lineTo(size.width * .22, size.height * .13)
      ..lineTo(size.width * .30, size.height * .17)
      ..lineTo(size.width * .19, size.height * .28);
    canvas.drawPath(bolt, lightning);
    final glowLine = Paint()
      ..color = const Color(0xFF9D3FFF).withOpacity(.13 * glow)
      ..strokeWidth = 20
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    canvas.drawPath(bolt, glowLine);

    final floor = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x00130724), Color(0xCC17082C), Color(0xFF080313)],
      ).createShader(Rect.fromLTWH(0, size.height * .68, size.width, size.height * .32));
    canvas.drawRect(Rect.fromLTWH(0, size.height * .68, size.width, size.height * .32), floor);
  }

  @override
  bool shouldRepaint(covariant _RoyalNightPainter oldDelegate) => oldDelegate.glow != glow;
}

class _CrestOrnamentPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()
      ..color = const Color(0xFFFFD56F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final fine = Paint()
      ..color = const Color(0xFFFFE6A0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final center = Offset(size.width / 2, size.height / 2 + 5);
    for (final side in [-1, 1]) {
      final wing = Path()
        ..moveTo(center.dx + side * 66, center.dy + 35)
        ..quadraticBezierTo(center.dx + side * 102, center.dy + 8, center.dx + side * 96, center.dy - 46)
        ..quadraticBezierTo(center.dx + side * 83, center.dy - 23, center.dx + side * 69, center.dy - 26)
        ..quadraticBezierTo(center.dx + side * 82, center.dy + 1, center.dx + side * 66, center.dy + 35);
      canvas.drawPath(wing, gold);
      for (var i = 0; i < 5; i++) {
        final feather = Path()
          ..moveTo(center.dx + side * (70 + i * 4), center.dy + 27 - i * 11)
          ..quadraticBezierTo(center.dx + side * (110 + i * 2), center.dy + 8 - i * 13, center.dx + side * (91 + i * 3), center.dy - 28 - i * 4);
        canvas.drawPath(feather, fine);
      }
    }
    final base = Path()
      ..moveTo(center.dx - 70, center.dy + 57)
      ..quadraticBezierTo(center.dx, center.dy + 80, center.dx + 70, center.dy + 57);
    canvas.drawPath(base, gold);
  }

  @override
  bool shouldRepaint(covariant _CrestOrnamentPainter oldDelegate) => false;
}
