import 'package:flutter/material.dart';

import 'ply_theme.dart';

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
        ?.copyWith(color: p.muted);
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
                Icon(Icons.play_arrow_rounded, size: 14, color: p.muted),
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
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2,
                          color: value == selected
                              ? p.text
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
                    height: 28,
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
