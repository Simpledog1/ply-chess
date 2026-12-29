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
    this.trailing,
    this.about,
    this.spread = false,
  });
  final String title;
  final List<Widget> children;

  /// Shares out the spare height when the card is taller than it needs.
  final bool spread;

  /// An action or note on the right of the title.
  final Widget? trailing;

  /// How the figures are worked out, shown on the title.
  final String? about;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: Theme.of(context).textTheme.titleMedium);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: PlyPalette.of(context).panelBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: spread
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(
              children: [
                Expanded(
                  child: about == null
                      ? heading
                      : Tooltip(message: about!, child: heading),
                ),
                ?trailing,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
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
