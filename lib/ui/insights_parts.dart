import 'package:flutter/material.dart';

import '../theme/ply_theme.dart';

/// A page section: a card on the panel surface with a title, an optional
/// action beside the title, then its content.
class InsightsSection extends StatelessWidget {
  const InsightsSection({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.about,
  });
  final String title;
  final List<Widget> children;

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
        children: [
          Row(
            children: [
              Expanded(
                child: about == null
                    ? heading
                    : Tooltip(message: about!, child: heading),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: Space.sm),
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
