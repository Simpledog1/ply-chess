import 'package:flutter/material.dart';

/// The two colours of Ply's logo.
const logoInk = Color(0xFFAAAAAA);
const logoGround = Color(0xFF161512);

/// Ply's mark: a knight in one line of straight strokes with rounded corners.
/// Fills its square box like an icon; [tight] drops the icon margin so the
/// knight can sit beside text.
class PlyMark extends StatelessWidget {
  const PlyMark({
    super.key,
    required this.size,
    this.color = logoInk,
    this.tight = false,
  });

  final double size;
  final Color color;
  final bool tight;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(color, tight));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.tight);
  final Color color;
  final bool tight;

  /// Drawn on a 512 square: chest, throat, chin, muzzle, brow, ear, back.
  static final _knight = Path()
    ..addPolygon(const [
      Offset(180, 420),
      Offset(188, 356),
      Offset(274, 268),
      Offset(268, 246),
      Offset(198, 288),
      Offset(150, 298),
      Offset(112, 258),
      Offset(196, 146),
      Offset(240, 128),
      Offset(252, 76),
      Offset(296, 128),
      Offset(362, 164),
      Offset(404, 252),
      Offset(408, 420),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    final view = tight
        ? const Rect.fromLTWH(66, 54, 388, 388)
        : const Rect.fromLTWH(0, 0, 512, 512);
    canvas.scale(size.width / view.width);
    canvas.translate(-view.left, -view.top);
    // A heavier line keeps the shape readable at taskbar and header sizes.
    final heavy = size.width <= 32;
    canvas.drawPath(
      _knight,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = heavy ? 46 : 34
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(244, 192),
      heavy ? 25 : 19,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.tight != tight;
}
