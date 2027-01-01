import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../analysis/review.dart' show MoveClass;
import 'ply_theme.dart';
import 'widgets.dart' show ResultSquare;

/// The chart colour: Catppuccin's blue, which no move rating uses.
Color chartColor(BuildContext context) => PlyPalette.of(context).blue;

/// The empty part of rings and bars: Surface0 on a panel, but see-through, so
/// it also shows on cards of that colour.
Color _trackColor(BuildContext context) => PlyPalette.of(context).text
    .withValues(
      alpha: Theme.of(context).brightness == Brightness.dark ? 0.11 : 0.28,
    );

/// How long charts take to draw themselves; nothing with animations off.
Duration chartMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 350);

/// Animates [value] from nothing on first show, then from its last value.
class _Grow extends StatelessWidget {
  const _Grow(this.value, this.builder);
  final double value;
  final Widget Function(double value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: chartMotion(context),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => builder(v),
  );
}

/// Tells [builder] whether the pointer is over it.
class HoverRegion extends StatefulWidget {
  const HoverRegion({super.key, required this.builder});
  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverRegion> createState() => _HoverRegionState();
}

class _HoverRegionState extends State<HoverRegion> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: widget.builder(context, _hovered),
  );
}

/// A number in equal-width digits with a smaller, muted unit; a dash for null.
class PlyFigure extends StatelessWidget {
  const PlyFigure(this.value, {super.key, this.style});
  final String? value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = (style ?? Theme.of(context).textTheme.titleLarge!).copyWith(
      fontFeatures: tabularFigures,
    );
    return Text.rich(
      TextSpan(
        text: value ?? '–',
        children: [
          if (value != null)
            TextSpan(
              text: '%',
              style: TextStyle(
                fontSize: base.fontSize! * 0.72,
                color: PlyPalette.of(context).muted,
              ),
            ),
        ],
      ),
      style: base,
    );
  }
}

// --- rings --------------------------------------------------------------------

double _ringWidth(double size) => (size * 0.085).clamp(4.0, 10.0);

/// A progress ring: [value] (0–1) of the circle, with [child] in the middle.
class PlyRadialGauge extends StatelessWidget {
  const PlyRadialGauge({
    super.key,
    required this.value,
    required this.color,
    this.size = 96,
    this.child,
  });

  final double value;
  final Color color;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final track = _trackColor(context);
    return SizedBox.square(
      dimension: size,
      child: _Grow(
        value.clamp(0.0, 1.0),
        (v) => CustomPaint(
          painter: _GaugePainter(v, color, track),
          child: Center(
            child: SizedBox(
              width: size * 0.8,
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value, this.color, this.track);
  final double value;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final width = _ringWidth(size.width);
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    if (value <= 0) return;
    if (value >= 1) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = color);
      return;
    }
    // The round ends count towards the value, so 96% never looks closed.
    final cap = width / rect.width;
    final sweep = math.pi * 2 * value;
    canvas.drawArc(
      rect,
      -math.pi / 2 + cap,
      math.max(0.001, sweep - cap * 2),
      false,
      // The paint's own opacity also applies to its shader.
      paint
        ..color = color
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          endAngle: sweep,
          colors: [color.withValues(alpha: 0.6), color],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// A named share of a whole.
typedef PlySegment = ({String label, int value, Color color});

/// A ring of [segments] with gaps and a legend. Pointing at one, on the ring
/// or in the legend, dims the others and shows its share in the middle.
class PlyDonutChart extends StatefulWidget {
  const PlyDonutChart({
    super.key,
    required this.segments,
    required this.figure,
    required this.caption,
    this.size = 96,
  });

  final List<PlySegment> segments;

  /// The percentage in the middle while nothing is pointed at.
  final String? figure;
  final String caption;
  final double size;

  @override
  State<PlyDonutChart> createState() => _PlyDonutChartState();
}

class _PlyDonutChartState extends State<PlyDonutChart> {
  int? _hover;

  int get _total => widget.segments.fold(0, (n, s) => n + s.value);

  void _point(int? i) {
    if (i != _hover) setState(() => _hover = i);
  }

  /// The segment under [at], a point in the ring's box.
  int? _segmentAt(Offset at) {
    final d = at - Offset(widget.size / 2, widget.size / 2);
    final outer = widget.size / 2;
    if (_total == 0 ||
        d.distance > outer ||
        d.distance < outer - _ringWidth(widget.size) - 6) {
      return null;
    }
    final turn = (math.atan2(d.dy, d.dx) / (math.pi * 2) + 0.25) % 1.0;
    var end = 0.0;
    for (final (i, s) in widget.segments.indexed) {
      end += s.value / _total;
      if (s.value > 0 && turn <= end) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final hover = _hover;
    final shown = hover == null ? null : widget.segments[hover];
    return Row(
      children: [
        MouseRegion(
          onHover: (e) => _point(_segmentAt(e.localPosition)),
          onExit: (_) => _point(null),
          child: SizedBox.square(
            dimension: widget.size,
            child: _Grow(
              1,
              (t) => CustomPaint(
                painter: _DonutPainter(
                  widget.segments,
                  t,
                  hover,
                  _trackColor(context),
                ),
                child: Center(
                  child: SizedBox.square(
                    dimension: widget.size * 0.76,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PlyFigure(
                            shown == null
                                ? widget.figure
                                : '${(shown.value / math.max(1, _total) * 100).round()}',
                          ),
                          Text(
                            shown?.label.toLowerCase() ?? widget.caption,
                            style: muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.xl),
        Expanded(
          child: Column(
            children: [
              for (final (i, s) in widget.segments.indexed)
                MouseRegion(
                  onEnter: (_) => _point(i),
                  onExit: (_) => _point(null),
                  child: Opacity(
                    opacity: hover == null || hover == i ? 1 : 0.45,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          LegendDot(s.color),
                          const SizedBox(width: Space.sm),
                          Expanded(child: Text(s.label, style: muted)),
                          Text(
                            '${s.value}',
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments, this.t, this.hover, this.track);
  final List<PlySegment> segments;

  /// How much of the ring is drawn yet (0–1).
  final double t;
  final int? hover;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final width = _ringWidth(size.width);
    final rect = (Offset.zero & size).deflate(width / 2);
    final shown = [
      for (final (i, s) in segments.indexed)
        if (s.value > 0) (i, s),
    ];
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (shown.length < 2) {
      final (i, s) = shown.firstOrNull ?? (0, null);
      canvas.drawArc(rect, 0, math.pi * 2, false, stroke(track));
      if (s != null) {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          math.pi * 2 * t,
          false,
          stroke(_tone(i, s.color)),
        );
      }
      return;
    }
    final total = shown.fold(0, (n, s) => n + s.$2.value);
    final radius = rect.width / 2;
    final gap = 3 / radius, cap = width / 2 / radius;
    var start = -math.pi / 2;
    for (final (i, s) in shown) {
      final sweep = math.pi * 2 * s.value / total * t;
      final paint = stroke(_tone(i, s.color));
      final inner = sweep - gap - cap * 2;
      // Round ends need room; a sliver is drawn square at its true size.
      if (inner > 0) {
        canvas.drawArc(
          rect,
          start + gap / 2 + cap,
          inner,
          false,
          paint..strokeCap = StrokeCap.round,
        );
      } else {
        canvas.drawArc(
          rect,
          start + gap / 2,
          math.max(0.02, sweep - gap),
          false,
          paint,
        );
      }
      start += sweep;
    }
  }

  Color _tone(int i, Color c) =>
      hover == null || hover == i ? c : c.withValues(alpha: 0.28);

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.t != t ||
      old.hover != hover ||
      old.track != track ||
      !listEquals(old.segments, segments);
}

/// The coloured dot beside a legend's label.
class LegendDot extends StatelessWidget {
  const LegendDot(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

// --- bars ---------------------------------------------------------------------

/// The rate a full track stands for when the highest of [rates] is drawn on
/// it: 40%, 50%, 60%, 80% or 100%, always with some room to spare. Bars that
/// are compared share one ceiling, and say it ([scaleLabel]).
double barCeiling(Iterable<double> rates) {
  final top = rates.fold(0.0, math.max);
  // Compared in whole percents, as the figures beside the bars are.
  final pct = (top * 100).round();
  return pct <= 35
      ? 0.4
      : pct <= 45
      ? 0.5
      : pct <= 55
      ? 0.6
      : pct <= 75
      ? 0.8
      : 1;
}

/// `0–40%`: what the tracks of a column of bars stand for.
String scaleLabel(double ceiling) => '0–${(ceiling * 100).round()}%';

/// Below a set of bars with one [ceiling]: what the line on them means, with
/// an arrow to it, and what the end of the track stands for.
class PlyBarScale extends StatelessWidget {
  const PlyBarScale({
    super.key,
    required this.ceiling,
    this.marker,
    this.markerLabel = '',
  });
  final double ceiling;
  final double? marker;
  final String markerLabel;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: p.muted, fontFeatures: tabularFigures);
    final end = Text(scaleLabel(ceiling), style: style);
    final m = marker;
    if (m == null) {
      return Align(alignment: Alignment.centerRight, child: end);
    }
    final at = (m / ceiling).clamp(0.0, 1.0);
    final right = at <= 0.5;
    final arrow = Icon(Icons.arrow_upward, size: 10, color: p.muted);
    // The caption takes the wider side of the line.
    final caption = Transform.translate(
      offset: Offset(right ? -4 : 6, 0),
      child: Row(
        mainAxisAlignment: right
            ? MainAxisAlignment.start
            : MainAxisAlignment.end,
        children: [
          if (right) ...[arrow, const SizedBox(width: 2)],
          Flexible(
            child: Text(
              markerLabel,
              textAlign: right ? TextAlign.start : TextAlign.end,
              style: style,
            ),
          ),
          if (!right) ...[const SizedBox(width: 2), arrow],
        ],
      ),
    );
    final left = (at * 1000).round();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (left > 0)
          Expanded(
            flex: left,
            child: right ? const SizedBox.shrink() : caption,
          ),
        if (left < 1000)
          Expanded(
            flex: 1000 - left,
            child: right
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: caption),
                      end,
                    ],
                  )
                : Align(
                    alignment: Alignment.topRight,
                    child: FittedBox(fit: BoxFit.scaleDown, child: end),
                  ),
          ),
      ],
    );
  }
}

/// A thin bar from 0 to [ceiling] (the whole, unless a set of low rates
/// shares a closer one: see [barCeiling]). [marker] is a reference line on
/// the same scale. With a [label] the bar gets a heading with [value], [note]
/// and a [trailing] button.
class PlyComparisonBar extends StatelessWidget {
  const PlyComparisonBar({
    super.key,
    required this.fraction,
    required this.color,
    this.marker,
    this.label,
    this.value = '',
    this.note = '',
    this.ceiling = 1,
    this.trailing,
  });

  final double fraction;
  final Color color;
  final double? marker;
  final String? label;
  final String value, note;

  /// The rate at the end of the track.
  final double ceiling;
  final Widget? trailing;

  static const _height = 6.0;

  /// How far the reference line stands out above and below the bar.
  static const _overhang = 3.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final bar = SizedBox(
      width: double.infinity,
      height: _height + (marker == null ? 0 : _overhang * 2),
      child: _Grow(
        (fraction / ceiling).clamp(0.0, 1.0),
        (v) => CustomPaint(
          painter: _BarPainter(
            v,
            marker == null ? null : (marker! / ceiling).clamp(0.0, 1.0),
            color: color,
            track: _trackColor(context),
            line: p.text,
            surface: p.panel,
          ),
        ),
      ),
    );
    if (label == null) return bar;
    final noteStyle = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (crowded(context)) ...[
            Text(label!),
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (value.isNotEmpty)
                  Text(value, style: theme.textTheme.labelLarge),
                if (note.isNotEmpty) Text(note, style: noteStyle),
                ?trailing,
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(child: Text(label!)),
                Text(value, style: theme.textTheme.labelLarge),
                if (note.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Text(note, style: noteStyle),
                ],
                if (trailing != null) ...[const SizedBox(width: 10), trailing!],
              ],
            ),
          const SizedBox(height: Space.xs),
          bar,
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(
    this.fraction,
    this.marker, {
    required this.color,
    required this.track,
    required this.line,
    required this.surface,
  });
  final double fraction;
  final double? marker;
  final Color color, track, line, surface;

  @override
  void paint(Canvas canvas, Size size) {
    const h = PlyComparisonBar._height;
    final top = (size.height - h) / 2;
    final whole = RRect.fromLTRBR(
      0,
      top,
      size.width,
      top + h,
      const Radius.circular(h / 2),
    );
    canvas.drawRRect(whole, Paint()..color = track);
    if (fraction > 0) {
      canvas.save();
      canvas.clipRRect(whole);
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          top,
          size.width * fraction,
          top + h,
          const Radius.circular(h / 2),
        ),
        Paint()..color = color,
      );
      canvas.restore();
    }
    final m = marker;
    if (m == null) return;
    final x = (size.width - 2) * m;
    // A ring of the surface keeps the line apart from the bar.
    canvas.drawRect(
      Rect.fromLTWH(x - 1.5, top, 5, h),
      Paint()..color = surface,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(x, 0, x + 2, size.height, const Radius.circular(1)),
      Paint()..color = line,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.fraction != fraction ||
      old.marker != marker ||
      old.color != color ||
      old.track != track ||
      old.line != line ||
      old.surface != surface;
}

/// One bar split into the shares of [parts], with a small gap between them.
class PlyShareBar extends StatelessWidget {
  const PlyShareBar(this.parts, {super.key, this.of = 'your errors'});
  final List<PlySegment> parts;

  /// What the parts add up to, for the tooltips.
  final String of;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold(0, (n, s) => n + s.value);
    if (total == 0) return const SizedBox.shrink();
    final shown = [
      for (final s in parts)
        if (s.value > 0) s,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(controlRadius),
      child: Row(
        children: [
          for (final (i, s) in shown.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              flex: s.value,
              child: Tooltip(
                message:
                    '${s.label}: ${(s.value / total * 100).round()}% of $of '
                    '(${s.value})',
                child: Container(height: 8, color: s.color),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// How far a rate has moved, in percentage points of the rounded figures
/// shown beside it: green for the better, red for the worse.
class PlyDeltaBadge extends StatelessWidget {
  const PlyDeltaBadge({super.key, required this.from, required this.to});

  /// Rates of going wrong (0–1), so lower is better.
  final double from, to;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final d = (to * 100).round() - (from * 100).round();
    final ink = d == 0
        ? p.muted
        : classInk(context, d < 0 ? MoveClass.best : MoveClass.blunder);
    final unit = d.abs() == 1 ? 'pt' : 'pts';
    return Semantics(
      label: d == 0
          ? 'no change'
          : '${d < 0 ? 'down' : 'up'} ${d.abs()} percentage '
                '${d.abs() == 1 ? 'point' : 'points'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 7, 1),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(PlyCorners.of(context).pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              d == 0
                  ? Icons.remove
                  : d < 0
                  ? Icons.arrow_downward
                  : Icons.arrow_upward,
              size: 12,
              color: ink,
            ),
            const SizedBox(width: 2),
            Text(
              '${d.abs()} $unit',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: ink, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

// --- lines --------------------------------------------------------------------

/// A smooth line through [at] (left to right) that never rises above or dips
/// below the points it joins (monotone cubic, Fritsch–Carlson).
Path monotonePath(List<Offset> at) {
  final path = Path()..moveTo(at.first.dx, at.first.dy);
  final n = at.length;
  if (n < 2) return path;
  final slope = [
    for (var i = 0; i < n - 1; i++)
      (at[i + 1].dy - at[i].dy) / (at[i + 1].dx - at[i].dx),
  ];
  final tangent = [
    slope.first,
    for (var i = 1; i < n - 1; i++)
      // The harmonic mean stays within three times either slope, which is
      // what keeps the curve monotone; a turning point gets a flat tangent.
      slope[i - 1] * slope[i] <= 0
          ? 0.0
          : 2 * slope[i - 1] * slope[i] / (slope[i - 1] + slope[i]),
    slope.last,
  ];
  for (var i = 0; i < n - 1; i++) {
    final a = at[i], b = at[i + 1];
    final third = (b.dx - a.dx) / 3;
    path.cubicTo(
      a.dx + third,
      a.dy + tangent[i] * third,
      b.dx - third,
      b.dy - tangent[i + 1] * third,
      b.dx,
      b.dy,
    );
  }
  return path;
}

/// A smooth line over a fading fill, with dashed gridlines, a crosshair and a
/// tooltip under the pointer. [values], [grid] and [baseline] run from 0
/// (bottom) to 1 (top).
class PlySparklineChart extends StatefulWidget {
  const PlySparklineChart({
    super.key,
    required this.values,
    required this.semanticLabel,
    this.grid = const [],
    this.baseline,
    this.markers = const [],
    this.current,
    this.insets = const EdgeInsets.all(6),
    this.tooltip,
    this.onSelect,
    this.onScrub,
  });

  final List<double> values;
  final String semanticLabel;
  final List<double> grid;

  /// A solid reference line, e.g. an even game.
  final double? baseline;

  /// Dots on the line: which value, and the colour.
  final List<(int, Color)> markers;

  /// The value a line in the accent colour stands on.
  final int? current;

  /// Room around the plot, inside the widget.
  final EdgeInsets insets;
  final Widget Function(int i)? tooltip;

  /// A click, and every new value reached while dragging.
  final ValueChanged<int>? onSelect, onScrub;

  @override
  State<PlySparklineChart> createState() => _PlySparklineChartState();
}

class _PlySparklineChartState extends State<PlySparklineChart> {
  int? _hover;
  int? _scrubbed;

  static const _tipWidth = 156.0;

  @override
  Widget build(BuildContext context) {
    final n = widget.values.length;
    if (n < 2) return const SizedBox.expand();
    final p = PlyPalette.of(context);
    final color = chartColor(context);
    final insets = widget.insets;
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        final plot = insets.deflateRect(Offset.zero & size);
        double y(double v) => plot.bottom - plot.height * v;
        final at = [
          for (final (i, v) in widget.values.indexed)
            Offset(plot.left + plot.width * i / (n - 1), y(v)),
        ];
        int nearest(Offset o) =>
            ((o.dx - plot.left) / plot.width * (n - 1)).round().clamp(0, n - 1);
        void scrub(Offset o) {
          final i = nearest(o);
          if (i != _hover) setState(() => _hover = i);
          if (i == _scrubbed) return;
          _scrubbed = i;
          widget.onScrub?.call(i);
        }

        final hover = _hover == null || _hover! >= n ? null : _hover;
        final tip = hover == null ? null : widget.tooltip?.call(hover);
        return Semantics(
          label: widget.semanticLabel,
          child: MouseRegion(
            cursor: widget.onSelect == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            onHover: (e) {
              final i = nearest(e.localPosition);
              if (i != _hover) setState(() => _hover = i);
            },
            onExit: (_) => setState(() => _hover = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final i = nearest(d.localPosition);
                // Touch has no hover: a tap shows the figures instead.
                if (widget.onSelect == null) setState(() => _hover = i);
                widget.onSelect?.call(i);
              },
              onHorizontalDragStart: widget.onScrub == null
                  ? null
                  : (d) {
                      _scrubbed = null;
                      scrub(d.localPosition);
                    },
              onHorizontalDragUpdate: widget.onScrub == null
                  ? null
                  : (d) => scrub(d.localPosition),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: _Grow(
                        1,
                        (t) => CustomPaint(
                          painter: _LinePainter(
                            at,
                            t: t,
                            plot: plot,
                            grid: [for (final v in widget.grid) y(v)],
                            baseline: widget.baseline == null
                                ? null
                                : y(widget.baseline!),
                            markers: widget.markers,
                            color: color,
                            line: p.line,
                            muted: p.muted,
                            surface: p.panel,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CrosshairPainter(
                        plot: plot,
                        current: widget.current == null
                            ? null
                            : at[widget.current!.clamp(0, n - 1)],
                        hover: hover == null ? null : at[hover],
                        accent: Theme.of(context).colorScheme.primary,
                        color: color,
                        text: p.text,
                        surface: p.panel,
                      ),
                    ),
                  ),
                  if (tip != null)
                    Positioned(
                      left: (at[hover!].dx - _tipWidth / 2).clamp(
                        0.0,
                        math.max(0.0, size.width - _tipWidth),
                      ),
                      // On the side of the chart the point is not on.
                      top: at[hover].dy < size.height / 2 ? null : 4,
                      bottom: at[hover].dy < size.height / 2 ? 4 : null,
                      width: _tipWidth,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.sm,
                            vertical: Space.xs,
                          ),
                          decoration: BoxDecoration(
                            color: p.raised,
                            borderRadius: BorderRadius.circular(controlRadius),
                            border: Border.all(color: p.edge),
                          ),
                          child: tip,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(
    this.at, {
    required this.t,
    required this.plot,
    required this.grid,
    required this.baseline,
    required this.markers,
    required this.color,
    required this.line,
    required this.muted,
    required this.surface,
  });
  final List<Offset> at;

  /// How much of the line is drawn yet, from the left (0–1).
  final double t;
  final Rect plot;
  final List<double> grid;
  final double? baseline;
  final List<(int, Color)> markers;
  final Color color, line, muted, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final hair = Paint()..color = line;
    for (final y in grid) {
      for (var x = plot.left; x < plot.right; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, plot.right), y),
          hair,
        );
      }
    }
    if (baseline != null) {
      canvas.drawLine(
        Offset(plot.left, baseline!),
        Offset(plot.right, baseline!),
        Paint()..color = muted.withValues(alpha: 0.45),
      );
    }
    canvas.save();
    // Room for the round line end and the markers on both edges.
    canvas.clipRect(
      Rect.fromLTRB(
        plot.left - 8,
        -8,
        plot.left - 8 + (plot.width + 16) * t,
        size.height + 8,
      ),
    );
    final path = monotonePath(at);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(at.last.dx, plot.bottom)
        ..lineTo(at.first.dx, plot.bottom)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
        ).createShader(plot),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    for (final (i, c) in markers) {
      canvas.drawCircle(at[i], 5.5, Paint()..color = surface);
      canvas.drawCircle(at[i], 4, Paint()..color = c);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.t != t ||
      old.plot != plot ||
      old.baseline != baseline ||
      old.color != color ||
      old.line != line ||
      old.muted != muted ||
      old.surface != surface ||
      !listEquals(old.at, at) ||
      !listEquals(old.grid, grid) ||
      !listEquals(old.markers, markers);
}

/// What follows the pointer, apart from the line so that is not redrawn.
class _CrosshairPainter extends CustomPainter {
  _CrosshairPainter({
    required this.plot,
    required this.current,
    required this.hover,
    required this.accent,
    required this.color,
    required this.text,
    required this.surface,
  });
  final Rect plot;
  final Offset? current, hover;
  final Color accent, color, text, surface;

  @override
  void paint(Canvas canvas, Size size) {
    void line(Offset at, Color c, double width) => canvas.drawLine(
      Offset(at.dx, plot.top),
      Offset(at.dx, plot.bottom),
      Paint()
        ..color = c
        ..strokeWidth = width,
    );
    void dot(Offset at, Color c) {
      canvas.drawCircle(at, 6.5, Paint()..color = surface);
      canvas.drawCircle(at, 4.5, Paint()..color = c);
    }

    if (current != null) {
      line(current!, accent, 2);
      dot(current!, accent);
    }
    if (hover != null) {
      line(hover!, text.withValues(alpha: 0.4), 1);
      dot(hover!, text);
    }
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.plot != plot ||
      old.current != current ||
      old.hover != hover ||
      old.accent != accent ||
      old.color != color ||
      old.text != text ||
      old.surface != surface;
}

// --- the puzzle matrix --------------------------------------------------------

/// One puzzle of a [PlyPuzzleMatrix]; no [outcome] while still to come. Only
/// results that need telling apart without colour carry an icon.
typedef PlyPuzzleTile = ({String tooltip, (Color, IconData?)? outcome});

/// Every puzzle of a set as a small tile, with a ring on [current].
class PlyPuzzleMatrix extends StatelessWidget {
  const PlyPuzzleMatrix({
    super.key,
    required this.tiles,
    required this.current,
  });
  final List<PlyPuzzleTile> tiles;
  final int current;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final (i, t) in tiles.indexed)
        ResultSquare(
          tooltip: t.tooltip,
          outcome: t.outcome,
          current: i == current,
          size: 18,
        ),
    ],
  );
}
