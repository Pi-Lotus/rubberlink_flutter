import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Line icons used on Express, drawn on a 24×24 grid like the prototype.
enum ExpressGlyph {
  rubber,
  supplies,
  shop,
  household,
  other,
  places,
  history,
  bike,
  erick,
  pickup,
  truck,
}

class ExpressIcon extends StatelessWidget {
  final ExpressGlyph glyph;
  final Color color;
  final double size;

  /// Line thickness on the 24×24 grid.
  final double strokeWidth;

  const ExpressIcon(
    this.glyph, {
    super.key,
    this.color = const Color(0xFF1F6B45),
    this.size = 26,
    this.strokeWidth = 1.7,
  });

  /// The icon for a vehicle key from TransportService.
  static ExpressGlyph forVehicle(String key) => switch (key) {
    'bike' => ExpressGlyph.bike,
    'erick' => ExpressGlyph.erick,
    'truck' => ExpressGlyph.truck,
    _ => ExpressGlyph.pickup,
  };

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _ExpressPainter(glyph, color, strokeWidth),
      ),
    );
  }
}

class _ExpressPainter extends CustomPainter {
  final ExpressGlyph glyph;
  final Color color;
  final double strokeWidth;

  const _ExpressPainter(this.glyph, this.color, this.strokeWidth);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p);
    void circle(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, p);
    void poly(List<double> xy, {bool close = false}) {
      final path = Path()..moveTo(xy[0], xy[1]);
      for (var i = 2; i < xy.length; i += 2) {
        path.lineTo(xy[i], xy[i + 1]);
      }
      if (close) path.close();
      canvas.drawPath(path, p);
    }

    switch (glyph) {
      case ExpressGlyph.rubber:
        // A stack of sheets: a ribbed sheet on top of a pile.
        canvas.drawRect(const Rect.fromLTRB(5, 4, 19, 12), p);
        line(5, 8, 9, 4);
        line(5, 12, 13, 4);
        line(9, 12, 17, 4);
        line(13, 12, 19, 6);
        line(3, 14.5, 21, 14.5);
        line(3, 17.5, 21, 17.5);
        line(3, 20.5, 21, 20.5);
      case ExpressGlyph.supplies:
        // A pile of sacks: two on the ground, one on top.
        Path sack(double x) => Path()
          ..moveTo(x, 21)
          ..lineTo(x, 16)
          ..cubicTo(x, 15, x + 1, 14, x + 2, 14)
          ..lineTo(x + 6, 14)
          ..cubicTo(x + 7, 14, x + 8, 15, x + 8, 16)
          ..lineTo(x + 8, 21)
          ..close();
        canvas.drawPath(sack(3), p);
        canvas.drawPath(sack(13), p);
        canvas.drawPath(
          Path()
            ..moveTo(8, 14)
            ..lineTo(8, 9)
            ..cubicTo(8, 8, 9, 7, 10, 7)
            ..lineTo(14, 7)
            ..cubicTo(15, 7, 16, 8, 16, 9)
            ..lineTo(16, 14),
          p,
        );
        line(3, 21, 21, 21);
      case ExpressGlyph.shop:
        // A shopping bag.
        poly([5, 8, 19, 8, 17.8, 20, 6.2, 20], close: true);
        canvas.drawPath(
          Path()
            ..moveTo(9, 8)
            ..lineTo(9, 6.5)
            ..cubicTo(9, 4.8, 10.3, 3.5, 12, 3.5)
            ..cubicTo(13.7, 3.5, 15, 4.8, 15, 6.5)
            ..lineTo(15, 8),
          p,
        );
        line(9, 11.5, 9, 12);
        line(15, 11.5, 15, 12);
      case ExpressGlyph.household:
        // A sofa.
        canvas.drawPath(
          Path()
            ..moveTo(5, 11)
            ..lineTo(5, 8)
            ..cubicTo(5, 6.9, 5.9, 6, 7, 6)
            ..lineTo(17, 6)
            ..cubicTo(18.1, 6, 19, 6.9, 19, 8)
            ..lineTo(19, 11),
          p,
        );
        canvas.drawPath(
          Path()
            ..moveTo(3, 13)
            ..cubicTo(3, 11.9, 3.9, 11, 5, 11)
            ..cubicTo(6.1, 11, 7, 11.9, 7, 13)
            ..lineTo(7, 15)
            ..lineTo(17, 15)
            ..lineTo(17, 13)
            ..cubicTo(17, 11.9, 17.9, 11, 19, 11)
            ..cubicTo(20.1, 11, 21, 11.9, 21, 13)
            ..lineTo(21, 18)
            ..lineTo(3, 18)
            ..close(),
          p,
        );
        line(5, 18, 5, 20);
        line(19, 18, 19, 20);
      case ExpressGlyph.other:
        // A parcel box.
        poly([3.5, 7.5, 12, 3.5, 20.5, 7.5, 12, 11.5], close: true);
        poly([3.5, 7.5, 3.5, 16.5, 12, 20.5, 20.5, 16.5, 20.5, 7.5]);
        line(12, 11.5, 12, 20.5);
        line(7.8, 5.5, 16.3, 9.5);
      case ExpressGlyph.places:
        // A map pin.
        canvas.drawPath(
          Path()
            ..moveTo(12, 21)
            ..cubicTo(12, 21, 5.5, 14.8, 5.5, 9.8)
            ..cubicTo(5.5, 6.2, 8.4, 3.3, 12, 3.3)
            ..cubicTo(15.6, 3.3, 18.5, 6.2, 18.5, 9.8)
            ..cubicTo(18.5, 14.8, 12, 21, 12, 21)
            ..close(),
          p,
        );
        circle(12, 9.8, 2.3);
      case ExpressGlyph.history:
        // A clock with a turn-back arrow.
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 8.5),
          math.pi * 1.25,
          math.pi * 1.75,
          false,
          p,
        );
        line(6, 6, 3.5, 8.5);
        poly([3.5, 4, 3.5, 8.5, 8, 8.5]);
        poly([12, 7.5, 12, 12, 15, 14]);
      case ExpressGlyph.bike:
        // Motorbike with tank and seat.
        circle(5, 16.5, 3);
        circle(19, 16.5, 3);
        poly([5, 16.5, 9, 10.5, 14, 10.5, 16, 13.5, 19, 13.5]);
        poly([9, 10.5, 8, 8.5, 6, 8.5]);
        poly([14, 10.5, 15, 7.5, 17.5, 7.5]);
        line(10.5, 13.5, 15.5, 13.5);
      case ExpressGlyph.erick:
        poly([4, 16, 4, 8, 14, 8, 18, 12, 18, 16]);
        circle(6, 18.5, 1.5);
        circle(16, 18.5, 1.5);
        line(4, 12, 18, 12);
      case ExpressGlyph.pickup:
        // Ace mini truck: small cab, flat bed.
        poly([2, 13, 12, 13, 12, 17, 2, 17], close: true);
        poly([12, 8, 16, 8, 19, 12, 19, 17, 12, 17], close: true);
        poly([13, 9.5, 15.5, 9.5, 17.5, 12, 13, 12], close: true);
        circle(5.5, 18.5, 1.6);
        circle(16, 18.5, 1.6);
      case ExpressGlyph.truck:
        poly([2, 6, 14, 6, 14, 16, 2, 16], close: true);
        poly([14, 9, 18, 9, 21, 13, 21, 16, 14, 16]);
        circle(6, 17.5, 1.6);
        circle(17, 17.5, 1.6);
    }
  }

  @override
  bool shouldRepaint(_ExpressPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}
