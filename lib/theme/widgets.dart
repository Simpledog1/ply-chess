import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ply_theme.dart';

/// One square of a run of exercises (puzzles, drill positions): the outcome's
/// colour and icon, recessed while still to come, ringed when current.
class ResultSquare extends StatelessWidget {
  const ResultSquare({
    super.key,
    required this.tooltip,
    this.outcome,
    this.current = false,
    this.size = 22,
  });

  final String tooltip;
  final (Color, IconData?)? outcome;
  final bool current;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final o = outcome;
    final fill = o == null
        ? (current ? accent.withValues(alpha: 0.18) : p.background)
        : Color.lerp(p.panel, o.$1, 0.8)!;
    final icon = o?.$2;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 100),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(controlRadius),
          border: current
              ? Border.all(color: accent, width: 2)
              : Border.all(color: p.line),
        ),
        child: icon == null
            ? null
            : Icon(
                icon,
                size: size * 0.68,
                // Whichever ink stands out more on the fill.
                color:
                    contrastRatio(Colors.white, fill) >
                        contrastRatio(darkInk, fill)
                    ? Colors.white
                    : darkInk,
              ),
      ),
    );
  }
}

/// A short status in a tinted pill, such as `12/12` or `Low confidence`.
/// Without a [color] it is neutral.
class PlyPill extends StatelessWidget {
  const PlyPill(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = tintOf(context, color ?? PlyPalette.of(context).muted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: t.fill,
        borderRadius: BorderRadius.circular(PlyCorners.of(context).pill),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: t.ink,
          fontWeight: FontWeight.w600,
          fontFeatures: tabularFigures,
        ),
      ),
    );
  }
}

/// One choice out of a few, as equal parts of one rounded bar. The chosen part
/// has the accent's tint and border. Stacked when the text is too large to
/// have them side by side.
class PlySegments<T> extends StatelessWidget {
  const PlySegments({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
  });

  /// Each value with its label and an optional small note below it.
  final List<(T value, String label, String? note)> segments;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final text = Theme.of(context).textTheme;
    final tint = accentTint(context);
    final corner = PlyCorners.of(context).control;
    final radius = BorderRadius.circular(corner);
    Widget segment((T, String, String?) s) {
      final on = s.$1 == selected;
      final ink = on ? tint.ink : p.text;
      return Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: on ? tint.fill : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: on
                ? BorderSide(color: tint.edge, width: 1.5)
                : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: () => onSelected(s.$1),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.xs,
                vertical: 6,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    s.$2,
                    textAlign: TextAlign.center,
                    style: text.labelLarge?.copyWith(color: ink),
                  ),
                  if (s.$3 != null)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.$3!,
                        style: text.labelSmall?.copyWith(
                          color: on ? tint.ink : p.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    const border = 1.0, inset = 3.0;
    return Container(
      padding: const EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: p.background,
        // Around the same centre as the corners of the parts.
        borderRadius: BorderRadius.circular(corner + inset + border),
        border: Border.all(color: p.edge, width: border),
      ),
      // Every part is as tall as the tallest, also when stacked.
      child: IntrinsicHeight(
        child: Flex(
          direction: crowded(context) ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: inset,
          children: [for (final s in segments) Expanded(child: segment(s))],
        ),
      ),
    );
  }
}

/// Two cards side by side and equally tall where there is room
/// ([twoColumns]), stacked elsewhere. The flexes share out the width.
/// Neither may contain a LayoutBuilder outside a box of fixed height.
class SidePair extends StatelessWidget {
  const SidePair(this.a, this.b, {super.key, this.flexA = 1, this.flexB = 1});
  final Widget a, b;
  final int flexA, flexB;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => twoColumns(context, c.maxWidth)
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: flexA, child: a),
                const SizedBox(width: Space.md),
                Expanded(flex: flexB, child: b),
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              a,
              const SizedBox(height: Space.md),
              b,
            ],
          ),
  );
}

/// A small clickable chip, for a move or line that can be previewed.
class PlyChip extends StatelessWidget {
  const PlyChip({
    super.key,
    required this.label,
    required this.child,
    required this.onTap,
    required this.tooltip,
  });

  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final muted = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: p.mutedOn(p.raised));
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.raised,
        borderRadius: BorderRadius.circular(controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: 3,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$label ', style: muted),
                child,
                Icon(
                  Icons.play_arrow_rounded,
                  size: 14,
                  color: p.mutedOn(p.raised),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Text tabs with a thin underline under the chosen one.
class PlyTabs<T> extends StatelessWidget {
  const PlyTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> tabs;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    if (Theme.of(context).brightness == Brightness.light) {
      return _TabTrack<T>(
        tabs: tabs,
        selected: selected,
        onSelected: onSelected,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: value, value: label) in tabs.entries)
            Expanded(
              child: Semantics(
                selected: value == selected,
                button: true,
                child: InkWell(
                  onTap: () => onSelected(value),
                  child: Container(
                    height: _tabHeight(context, 32),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2,
                          color: value == selected
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      label,
                      style: style?.copyWith(
                        color: value == selected ? p.text : p.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A tab's height: [base] up to 150% text, then as tall as its label needs.
double _tabHeight(BuildContext context, double base) =>
    math.max(base, MediaQuery.textScalerOf(context).scale(26) - 11);

/// The light-surface form of [PlyTabs]: a darker track with a white pill,
/// edged, under the chosen tab.
class _TabTrack<T> extends StatelessWidget {
  const _TabTrack({
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final Map<T, String> tabs;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final style = Theme.of(context).textTheme.labelLarge;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 6),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(controlRadius + 2),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: value, value: label) in tabs.entries)
            Expanded(
              child: Semantics(
                selected: value == selected,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(controlRadius),
                  onTap: () => onSelected(value),
                  child: Container(
                    height: _tabHeight(context, 28),
                    alignment: Alignment.center,
                    decoration: value == selected
                        ? BoxDecoration(
                            color: p.panel,
                            borderRadius: BorderRadius.circular(controlRadius),
                            border: Border.all(color: p.edge),
                          )
                        : null,
                    child: Text(
                      label,
                      style: style?.copyWith(
                        color: value == selected ? p.text : p.mutedOn(p.raised),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
