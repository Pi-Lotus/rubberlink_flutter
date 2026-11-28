import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Express "Speed X" wordmark: EXPRESS in slanted capitals, an orange X,
/// and orange speed streaks shooting back from the E. Still, any size.
class ExpressWordmark extends StatelessWidget {
  final double fontSize;

  /// 0–1, repeating: makes the streaks pulse like the prototype. Null keeps
  /// them still (the Home button).
  final double? streakPhase;

  const ExpressWordmark({super.key, this.fontSize = 26, this.streakPhase});

  static const green = Color(0xFF1F6B45);
  static const orange = Color(0xFFB87512);

  @override
  Widget build(BuildContext context) {
    final streakW = fontSize * 0.92;
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            size: Size(streakW, fontSize),
            painter: _StreakPainter(orange, streakPhase),
          ),
          SizedBox(width: fontSize * 0.08),
          Transform(
            transform: Matrix4.skewX(-0.14),
            alignment: Alignment.center,
            child: Text.rich(
              const TextSpan(
                children: [
                  TextSpan(text: 'E'),
                  TextSpan(
                    text: 'X',
                    style: TextStyle(color: orange),
                  ),
                  TextSpan(text: 'PRESS'),
                ],
              ),
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                color: green,
                letterSpacing: fontSize * 0.04,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Express header logo: the Speed X wordmark, standing still.
class ExpressLogo extends StatelessWidget {
  const ExpressLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Express',
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: ExpressWordmark(fontSize: 26),
      ),
    );
  }
}

/// Three orange speed streaks, drawn on a 24×26 grid. With a [phase] they
/// pulse: fading between 20% and 55% and sliding 2 units back and forth,
/// once a second, as in the prototype.
class _StreakPainter extends CustomPainter {
  final Color color;
  final double? phase;

  const _StreakPainter(this.color, this.phase);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 26);
    var alpha = 1.0;
    var dx = 0.0;
    if (phase != null) {
      final wave = (1 - math.cos(phase! * 2 * math.pi)) / 2; // 0 → 1 → 0
      alpha = 0.2 + 0.35 * wave;
      dx = 2 - 4 * wave;
    }
    final p = Paint()
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(6 + dx, 6), Offset(22 + dx, 6), p);
    canvas.drawLine(Offset(2 + dx, 13), Offset(20 + dx, 13), p);
    canvas.drawLine(Offset(8 + dx, 20), Offset(20 + dx, 20), p);
  }

  @override
  bool shouldRepaint(_StreakPainter old) =>
      old.color != color || old.phase != phase;
}
