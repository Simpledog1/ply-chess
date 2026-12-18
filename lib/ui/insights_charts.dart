import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../theme/ply_theme.dart';
import 'board/chess_board.dart';

/// The chart colour: the board's slate blue, so it never reads as a move
/// rating.
Color chartColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? BoardColors.light
    : BoardColors.dark;

/// A ring of parts of [total], with [center] in the middle.
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.parts,
    required this.total,
    required this.center,
    this.size = 96,
  });

  final List<(double, Color)> parts;
  final double total;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(parts, total, PlyPalette.of(context).raised),
      child: Center(child: center),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.parts, this.total, this.track);
  final List<(double, Color)> parts;
  final double total;
  final Color track;

  static const _width = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_width / 2);
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width;
    canvas.drawArc(rect, 0, math.pi * 2, false, stroke(track));
    if (total <= 0) return;
    final shown = [
      for (final part in parts)
        if (part.$1 > 0) part,
    ];
    // Separate parts get a small gap; a single part keeps round ends.
    final gap = shown.length > 1 ? 3 / (rect.width / 2) : 0.0;
    var start = -math.pi / 2;
    for (final (value, color) in shown) {
      final sweep = math.pi * 2 * (value / total).clamp(0, 1);
      final paint = stroke(color);
      if (parts.length == 1) paint.strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.0, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.total != total || old.track != track || '${old.parts}' != '$parts';
}

/// Accuracy game by game, oldest first: gridlines, a filled line and a
/// tooltip on every game.
class TrendChart extends StatelessWidget {
  const TrendChart(this.points, {super.key});
  final List<(DateTime, double)> points;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _left = 34.0, _top = 20.0, _bottom = 8.0, _height = 150.0;

  String _date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final label = theme.textTheme.labelSmall!.copyWith(
      color: p.muted,
      fontFeatures: tabularFigures,
    );
    final values = [for (final t in points) t.$2];
    // Round bounds, so the gridlines read as whole tens.
    final lo = math.max(0, ((values.reduce(math.min) - 5) / 10).floor() * 10);
    final hi = math.min(100, ((values.reduce(math.max) + 2) / 10).ceil() * 10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _height,
          child: LayoutBuilder(
            builder: (context, c) {
              final width = c.maxWidth - _left - 8;
              double x(int i) => _left + width * i / (values.length - 1);
              double y(double v) =>
                  _top +
                  (_height - _top - _bottom) * (1 - (v - lo) / (hi - lo));
              final at = [
                for (var i = 0; i < values.length; i++)
                  Offset(x(i), y(values[i])),
              ];
              final slot = width / (values.length - 1);
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _TrendPainter(
                        at,
                        grid: [
                          for (final v in [lo, (lo + hi) / 2, hi])
                            y(v.toDouble()),
                        ],
                        left: _left,
                        floor: _height - _bottom,
                        color: chartColor(context),
                        line: p.line,
                        surface: p.panel,
                      ),
                    ),
                  ),
                  for (final v in [lo, (lo + hi) / 2, hi])
                    Positioned(
                      left: 0,
                      top: y(v.toDouble()) - 7,
                      child: Text('${v.round()}%', style: label),
                    ),
                  // The latest game is labelled on the chart.
                  Positioned(
                    right: 0,
                    top: math.max(0, at.last.dy - 20),
                    child: Text(
                      '${values.last.toStringAsFixed(1)}%',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                  for (var i = 0; i < at.length; i++)
                    Positioned(
                      left: at[i].dx - slot / 2,
                      width: slot,
                      top: 0,
                      bottom: 0,
                      child: Tooltip(
                        textStyle: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onInverseSurface,
                          fontFeatures: tabularFigures,
                        ),
                        message:
                            '${_date(points[i].$1)} · '
                            '${values[i].toStringAsFixed(1)}%',
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: _left),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_date(points.first.$1), style: label),
              Text(_date(points.last.$1), style: label),
            ],
          ),
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(
    this.at, {
    required this.grid,
    required this.left,
    required this.floor,
    required this.color,
    required this.line,
    required this.surface,
  });
  final List<Offset> at;
  final List<double> grid;
  final double left, floor;
  final Color color, line, surface;

  @override
  void paint(Canvas canvas, Size size) {
    for (final y in grid) {
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width, y),
        Paint()..color = line,
      );
    }
    final path = Path()..addPolygon(at, false);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(at.last.dx, floor)
        ..lineTo(at.first.dx, floor)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    // Dots would merge into a band past a few dozen games.
    for (final o in at.length <= 40 ? at : [at.last]) {
      canvas.drawCircle(o, 6, Paint()..color = surface);
      canvas.drawCircle(o, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => true;
}

/// A small board of a saved or missed position, with a caption.
class PositionCard extends StatelessWidget {
  const PositionCard({
    super.key,
    required this.position,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.onRemove,
  });

  /// Null when the stored position cannot be read.
  final Position? position;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? badge;
  final VoidCallback? onRemove;

  static const _size = 152.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return SizedBox(
      width: _size + Space.md,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(panelRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(
                  dimension: _size,
                  child: position == null
                      ? Icon(Icons.broken_image_outlined, color: p.muted)
                      : IgnorePointer(
                          child: ChessBoard(
                            position: position!,
                            orientation: position!.turn,
                            showCoordinates: false,
                          ),
                        ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (badge != null) ...[badge!, const SizedBox(width: 6)],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (onRemove != null)
                      InkWell(
                        onTap: onRemove,
                        child: Tooltip(
                          message: 'Remove',
                          child: Icon(Icons.close, size: 16, color: p.muted),
                        ),
                      ),
                  ],
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
