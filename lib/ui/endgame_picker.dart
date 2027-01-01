import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../theme/ply_theme.dart';
import '../training/endgame_catalog.dart';
import '../training/endgame_progress.dart';
import '../training/endgames.dart';

/// Category, theme and drill, as quiet compact rows. Picking a drill loads it
/// at once; the counts show what is solved (`3 / 4`).
class EndgamePicker extends StatelessWidget {
  const EndgamePicker({
    super.key,
    required this.progress,
    required this.category,
    required this.subcategory,
    required this.drill,
    required this.onCategory,
    required this.onSubcategory,
    required this.onDrill,
  });

  final EndgameProgress progress;
  final int category;
  final int subcategory;
  final EndgameDrill drill;
  final ValueChanged<int> onCategory;
  final ValueChanged<int> onSubcategory;
  final ValueChanged<EndgameDrill> onDrill;

  @override
  Widget build(BuildContext context) {
    final cat = endgameCategories[category];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (final (i, c) in endgameCategories.indexed)
              _CategoryButton(
                label: c.title,
                count: _count(progress.tally(c.drills).solved, c.drills.length),
                selected: i == category,
                onTap: () => onCategory(i),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        for (final (i, s) in cat.subcategories.indexed) ...[
          _SubcategoryRow(
            title: s.title,
            solved: progress.tally(s.drills).solved,
            total: s.drills.length,
            open: i == subcategory,
            onTap: () => onSubcategory(i),
          ),
          if (i == subcategory)
            for (final d in s.drills)
              _DrillRow(
                drill: d,
                solved: progress.solved(d.id),
                clean: progress.clean(d.id),
                selected: d.id == drill.id,
                onTap: () => onDrill(d),
              ),
        ],
      ],
    );
  }
}

String _count(int solved, int total) => '$solved / $total';

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final String count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final style = Theme.of(context).textTheme.labelMedium;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.card : Colors.transparent,
        borderRadius: BorderRadius.circular(controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: 5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: style?.copyWith(color: selected ? p.text : p.muted),
                ),
                const SizedBox(width: 6),
                Text(
                  count,
                  style: style?.copyWith(
                    color: p.muted,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubcategoryRow extends StatelessWidget {
  const _SubcategoryRow({
    required this.title,
    required this.solved,
    required this.total,
    required this.open,
    required this.onTap,
  });
  final String title;
  final int solved;
  final int total;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final done = solved == total;
    return InkWell(
      borderRadius: BorderRadius.circular(controlRadius),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 7),
        child: Row(
          children: [
            Icon(
              open ? Icons.expand_more : Icons.chevron_right,
              size: 16,
              color: p.muted,
            ),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: open ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (done)
              Icon(
                Icons.check,
                size: 14,
                color: classColor(context, MoveClass.best),
              ),
            if (done) const SizedBox(width: Space.xs),
            Text(
              _count(solved, total),
              style: theme.textTheme.labelMedium?.copyWith(
                color: p.muted,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrillRow extends StatelessWidget {
  const _DrillRow({
    required this.drill,
    required this.solved,
    required this.clean,
    required this.selected,
    required this.onTap,
  });
  final EndgameDrill drill;
  final bool solved;
  final bool clean;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    return Material(
      color: selected ? p.card : Colors.transparent,
      borderRadius: BorderRadius.circular(controlRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 6, Space.sm, 6),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: solved
                    ? Tooltip(
                        message: clean ? 'Solved cleanly' : 'Solved with help',
                        child: Icon(
                          Icons.check,
                          size: 14,
                          color: clean
                              ? classColor(context, MoveClass.best)
                              : p.muted,
                        ),
                      )
                    : null,
              ),
              Expanded(
                child: Text(
                  drill.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: selected ? p.text : p.text.withValues(alpha: 0.82),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Text(
                drill.goal == EndgameGoal.win ? 'Win' : 'Draw',
                style: theme.textTheme.labelSmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
