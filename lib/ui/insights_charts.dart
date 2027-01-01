import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
import 'board/chess_board.dart';
import 'dates.dart';

/// Accuracy game by game, oldest first: a smooth line, the latest value in a
/// pill beside it, and the game under the pointer.
class TrendChart extends StatelessWidget {
  const TrendChart(this.points, {super.key});

  /// (date, accuracy, opponent) of each game.
  final List<(DateTime, double, String?)> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final label = theme.textTheme.labelSmall!.copyWith(color: p.muted);
    final values = [for (final t in points) t.$2];
    // The room for the labels grows with the text size. The right side is
    // kept free for the latest value.
    final grow = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final height = 152 + 20 * grow;
    final insets = EdgeInsets.fromLTRB(
      12 + 28 * grow,
      12 * grow,
      18 + 44 * grow,
      8 * grow,
    );
    // Round bounds, so the gridlines read as whole tens.
    final lo = math.max(0, ((values.reduce(math.min) - 5) / 10).floor() * 10);
    final hi = math.min(100, ((values.reduce(math.max) + 2) / 10).ceil() * 10);
    double part(num v) => (v - lo) / (hi - lo);
    double y(num v) => insets.top + (height - insets.vertical) * (1 - part(v));
    final grid = [lo, (lo + hi) / 2, hi];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: PlySparklineChart(
                  values: [for (final v in values) part(v)],
                  semanticLabel:
                      'Accuracy over ${points.length} games, latest '
                      '${values.last.toStringAsFixed(1)}%',
                  grid: [for (final v in grid) part(v)],
                  // Dots would merge into a band past a few dozen games.
                  markers: [
                    for (var i = 0; i < values.length; i++)
                      if (values.length <= 40 || i == values.length - 1)
                        (i, chartColor(context)),
                  ],
                  insets: insets,
                  tooltip: (i) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${values[i].toStringAsFixed(1)}%',
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        [
                          shortDate(points[i].$1),
                          if (points[i].$3 != null) 'vs. ${points[i].$3}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: label,
                      ),
                    ],
                  ),
                ),
              ),
              for (final v in grid)
                Positioned(
                  left: 0,
                  top: y(v) - 7 * grow,
                  child: IgnorePointer(
                    child: Text('${v.round()}%', style: label),
                  ),
                ),
              Positioned(
                right: 0,
                top: (y(values.last) - 11 * grow).clamp(0, height - 22 * grow),
                child: IgnorePointer(
                  child: Container(
                    key: const ValueKey('latest accuracy'),
                    height: 22 * grow,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.raised,
                      borderRadius: BorderRadius.circular(11 * grow),
                      border: Border.all(color: p.line),
                    ),
                    child: Text(
                      '${values.last.toStringAsFixed(1)}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: insets.left, right: insets.right),
          child: SizedBox(
            height: 18 * grow,
            child: LayoutBuilder(
              builder: (context, c) => _dates(c.maxWidth, grow, label),
            ),
          ),
        ),
      ],
    );
  }

  /// The first and last date and, where there is room, up to two between
  /// them, each below its own game.
  Widget _dates(double width, double grow, TextStyle style) {
    final n = points.length;
    final room = 52 * grow;
    final between = ((width / room - 2) / 1.3).floor().clamp(0, 2);
    final ticks = <int>[0];
    for (var i = 1; i <= between; i++) {
      final at = ((n - 1) * i / (between + 1)).round();
      // Several games on one day need no second label.
      if (at > ticks.last &&
          at < n - 1 &&
          shortDate(points[at].$1) != shortDate(points[ticks.last].$1) &&
          shortDate(points[at].$1) != shortDate(points.last.$1)) {
        ticks.add(at);
      }
    }
    if (n > 1) ticks.add(n - 1);
    return Stack(
      children: [
        for (final (k, i) in ticks.indexed)
          Positioned(
            left: k == 0
                ? 0
                : i == n - 1
                ? null
                : width * i / (n - 1) - room / 2,
            right: k > 0 && i == n - 1 ? 0 : null,
            width: math.min(room, width / 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: k == 0
                  ? Alignment.centerLeft
                  : i == n - 1
                  ? Alignment.centerRight
                  : Alignment.center,
              child: Text(shortDate(points[i].$1), style: style),
            ),
          ),
      ],
    );
  }
}

/// The middle of a [MiniBoard]'s 1 px border.
class _InsideBorder extends CustomClipper<RRect> {
  const _InsideBorder();

  @override
  RRect getClip(Size size) =>
      BorderRadius.circular(miniBoardRadius)
          .toRRect(Offset.zero & size)
          .deflate(0.5);

  @override
  bool shouldReclip(_InsideBorder old) => false;
}

/// A small, framed, read-only board. While [active] it lifts off the page and
/// shows [actions] along its foot.
class MiniBoard extends StatelessWidget {
  const MiniBoard({
    super.key,
    required this.position,
    required this.orientation,
    required this.size,
    this.lastMove,
    this.active = false,
    this.actions = const [],
  });

  final Position position;
  final Side orientation;
  final double size;

  /// The move that led to [position]; never the one to find.
  final (Square, Square)? lastMove;
  final bool active;
  final List<Widget> actions;

  /// The side a board of [size] really gets: whole physical pixels a square.
  static double snap(BuildContext context, double size) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return (size * dpr / 8).floor() * 8 / dpr;
  }

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    // The board keeps to whole physical pixels per square; so does its frame.
    final side = snap(context, size);
    final radius = BorderRadius.circular(miniBoardRadius);
    return Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          if (active)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: active ? Theme.of(context).colorScheme.primary : p.line,
        ),
      ),
      child: Stack(
        children: [
          ClipRRect(
            // Half under the border, so no square shows outside it.
            clipper: const _InsideBorder(),
            child: IgnorePointer(
              child: ChessBoard(
                position: position,
                orientation: orientation,
                lastMove: lastMove,
                showCoordinates: false,
              ),
            ),
          ),
          if (active)
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: Space.xs,
                children: actions,
              ),
            ),
        ],
      ),
    );
  }
}

/// A small label on a hovered [MiniBoard]; without [onTap] the board's own
/// tap does it.
class BoardAction extends StatelessWidget {
  const BoardAction(this.label, {super.key, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final own = onTap != null;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
      decoration: BoxDecoration(
        color: own ? p.raised : scheme.primary,
        borderRadius: BorderRadius.circular(PlyCorners.of(context).pill),
        border: Border.all(color: own ? p.edge : scheme.primary),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: own ? p.text : scheme.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return own
        ? GestureDetector(onTap: onTap, child: pill)
        : IgnorePointer(child: pill);
  }
}

/// A small board of a saved or missed position, with a caption.
class PositionCard extends StatelessWidget {
  const PositionCard({
    super.key,
    required this.position,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.lastMove,
    this.badge,
    this.onPractice,
    this.onRemove,
    this.size,
    this.reviewed = false,
  });

  /// Null when the stored position cannot be read.
  final Position? position;
  final String title;
  final String subtitle;

  /// Opens the game at this position.
  final VoidCallback onTap;

  /// The move that led here.
  final (Square, Square)? lastMove;

  /// Drills this position alone.
  final VoidCallback? onPractice;
  final Widget? badge;
  final VoidCallback? onRemove;

  /// The board's side in a grid that lines its boards up edge to edge; null
  /// for the usual size with a margin around it.
  final double? size;

  /// Solved already: the board steps back behind a tag.
  final bool reviewed;

  static const _size = 152.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final side = size ?? _size;
    final board = position == null
        ? Icon(Icons.broken_image_outlined, color: p.muted)
        : null;
    return SizedBox(
      width: size ?? _size + Space.md,
      child: HoverRegion(
        builder: (context, hovered) => Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(miniBoardRadius),
            onTap: onTap,
            child: Padding(
              padding: size == null ? const EdgeInsets.all(6) : EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                    dimension: side,
                    child:
                        board ??
                        Stack(
                          children: [
                            Opacity(
                              opacity: reviewed && !hovered ? 0.5 : 1,
                              child: MiniBoard(
                                position: position!,
                                orientation: position!.turn,
                                size: side,
                                lastMove: lastMove,
                                active: hovered,
                                actions: [
                                  const BoardAction('Review'),
                                  if (onPractice != null)
                                    BoardAction('Practise', onTap: onPractice),
                                ],
                              ),
                            ),
                            if (reviewed)
                              Positioned(
                                top: 6,
                                left: 6,
                                child: PlyPill('Reviewed', color: p.green),
                              ),
                          ],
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
      ),
    );
  }
}
