import 'package:flutter/material.dart';

import '../theme/ply_theme.dart';

/// The page of Insights and Today, centred in the window.
const insightsPageWidth = 1100.0;
const insightsPagePadding = EdgeInsets.fromLTRB(16, 16, 16, 24);

/// A page section: a card on the panel surface with a title, an optional
/// action beside the title, then its content.
class InsightsSection extends StatelessWidget {
  const InsightsSection({
    super.key,
    required this.title,
    required this.children,
    this.titleStyle,
    this.trailing,
    this.action,
    this.about,
    this.spread = false,
  });
  final String title;
  final List<Widget> children;

  /// Set when the content, not the title, is what stands out.
  final TextStyle? titleStyle;

  /// Shares out the spare height when the card is taller than it needs.
  final bool spread;

  /// A note or controls on the right of the title.
  final Widget? trailing;

  /// A link on the right of the title. Its own padding hangs into the
  /// card's, so its label ends where the content does and the title sits as
  /// high as in a card without one.
  final TextButton? action;

  /// How the figures are worked out, shown on the title.
  final String? about;

  @override
  Widget build(BuildContext context) {
    final heading = Text(
      title,
      style: titleStyle ?? Theme.of(context).textTheme.titleMedium,
    );
    // With no room beside the title, the button goes below it.
    final below = action != null && crowded(context);
    final hang = action != null && !below;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: hang ? Space.lg - _hang : Space.lg,
        bottom: Space.lg,
      ),
      decoration: PlyPalette.of(context)
          .panelBox(radius: PlyCorners.of(context).panel),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: spread
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        children: [
          Padding(
            padding: hang
                ? const EdgeInsets.only(
                    left: Space.lg,
                    right: Space.lg - Space.md,
                  )
                : const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Row(
              children: [
                Expanded(
                  child: about == null
                      ? heading
                      : Tooltip(message: about!, child: heading),
                ),
                ?trailing,
                if (!below) ?action,
              ],
            ),
          ),
          if (below)
            Padding(
              padding: const EdgeInsets.only(left: Space.lg - Space.md),
              child: action,
            ),
          for (final child in children)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: child,
            ),
        ],
      ),
    );
  }

  /// How far a text button is taller than the title, above and below.
  static const _hang = 10.0;
}

/// A 1 px low-opacity line between rows.
class Hairline extends StatelessWidget {
  const Hairline({super.key});

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, color: PlyPalette.of(context).line);
}

/// A label and a number (or short text) in tabular figures.
class StatBlock extends StatelessWidget {
  const StatBlock({
    super.key,
    required this.label,
    required this.value,
    this.note,
  });
  final String label, value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: PlyPalette.of(context).muted,
      fontFeatures: tabularFigures,
    );
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: tabularFigures,
            ),
          ),
          if (note != null) Text(note!, style: muted),
        ],
      ),
    );
  }
}

/// Text style with tabular figures, for numbers that must line up.
TextStyle? tabular(TextStyle? s) => s?.copyWith(fontFeatures: tabularFigures);
