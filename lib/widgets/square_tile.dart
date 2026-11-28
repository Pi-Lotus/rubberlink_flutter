import 'package:flutter/material.dart';

/// Square tile used on Home and in the Khata: icon in a soft box, name below,
/// and an optional red dot (e.g. wages due).
class SquareTile extends StatelessWidget {
  final String title;
  final IconData icon;

  /// Drawn instead of [icon] when given (e.g. rupee with an arrow).
  final Widget? iconWidget;
  final Color color;
  final bool showDot;

  /// What the dot means, for screen readers.
  final String dotLabel;
  final VoidCallback onTap;

  const SquareTile({
    super.key,
    required this.title,
    required this.icon,
    this.iconWidget,
    required this.color,
    this.showDot = false,
    this.dotLabel = 'Needs attention',
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE5EAE6)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 48,
                    width: 48,
                    // Keeps a drawn icon at its own size instead of
                    // stretching it to fill the 48 × 48 box.
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: iconWidget ?? Icon(icon, size: 26, color: color),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1D2420),
                    ),
                  ),
                ],
              ),
            ),
            if (showDot)
              Positioned(
                top: 10,
                right: 10,
                child: Semantics(
                  label: dotLabel,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Color(0xFFB5473A),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Line rupee with an arrow beside it: down = money coming to you (Sales),
/// up = money going from you (Purchases). Same size and line weight as the
/// Material icons on the other tiles.
class RupeeArrowIcon extends StatelessWidget {
  final bool moneyIn;
  final Color color;
  final double size;

  const RupeeArrowIcon({
    super.key,
    required this.moneyIn,
    required this.color,
    this.size = 26,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RupeeArrowPainter(moneyIn: moneyIn, color: color),
    );
  }
}

/// Drawn on a 24 × 24 grid using the same 2..22 area as Material icons.
class _RupeeArrowPainter extends CustomPainter {
  final bool moneyIn;
  final Color color;

  const _RupeeArrowPainter({required this.moneyIn, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Rupee: two bars, the curve, and the leg.
    final rupee = Path()
      ..moveTo(3, 3.5)
      ..lineTo(14, 3.5)
      ..moveTo(3, 8.5)
      ..lineTo(14, 8.5)
      ..moveTo(6.5, 3.5)
      ..cubicTo(11.5, 3.5, 11.5, 13.5, 6.5, 13.5)
      ..lineTo(3, 13.5)
      ..lineTo(11.5, 21);
    canvas.drawPath(rupee, paint);

    // Arrow on the right, as tall as the rupee's lower half.
    final arrow = Path();
    if (moneyIn) {
      arrow
        ..moveTo(19, 9)
        ..lineTo(19, 20.5)
        ..moveTo(15.5, 17)
        ..lineTo(19, 20.5)
        ..lineTo(22.5, 17);
    } else {
      arrow
        ..moveTo(19, 20.5)
        ..lineTo(19, 9)
        ..moveTo(15.5, 12.5)
        ..lineTo(19, 9)
        ..lineTo(22.5, 12.5);
    }
    canvas.drawPath(arrow, paint);
  }

  @override
  bool shouldRepaint(_RupeeArrowPainter old) =>
      old.moneyIn != moneyIn || old.color != color;
}
