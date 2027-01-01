import 'package:flutter/material.dart' hide Focus;

import '../analysis/habit_copy.dart';
import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../training/focus_store.dart';
import '../training/remediation.dart';
import 'insights_actions.dart';
import 'insights_parts.dart';

/// The pinned habit as it stands now or, with none pinned, the one to
/// suggest: the recurring habit that costs the most.
HabitStat? focusStat(Insights ins, FocusStore? focus) {
  final f = focus?.active;
  if (f == null) {
    return suggestFocus(
      ins.habits,
      ins.reviewedGames,
      skip: focus?.finished ?? const {},
    );
  }
  return ins.habits
          .where((s) => s.habit == f.habit && s.key == f.key)
          .firstOrNull ??
      HabitStat(
        habit: f.habit,
        key: f.key,
        exposed: f.baselineExposure,
        hits: f.baselineHits,
      );
}

/// The top of the report: the one habit to work on now, what to do about it
/// and, once it is pinned, how it is going.
class FocusHero extends StatelessWidget {
  const FocusHero({
    super.key,
    required this.ins,
    required this.focus,
    required this.progress,
    required this.onReview,
  });

  final Insights ins;
  final FocusStore? focus;

  /// How the pinned habit is going on games played since (null before any).
  final FocusProgress? progress;

  /// "Review N positions": shows the habit's game snapshots.
  final void Function(HabitStat) onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    // The label is quiet: the habit's own sentence is the headline.
    Widget panel(
      List<Widget> children, {
      String title = 'Current focus',
      TextButton? action,
    }) => InsightsSection(
      title: title,
      titleStyle: muted,
      action: action,
      children: children,
    );

    if (ins.reviewedGames < minGamesForInsights) {
      return panel([
        Text(
          '${ins.reviewedGames} of $minGamesForInsights games reviewed',
          style: tabular(theme.textTheme.titleMedium),
        ),
        const SizedBox(height: Space.sm),
        PlyComparisonBar(
          fraction: ins.reviewedGames / minGamesForInsights,
          color: chartColor(context),
        ),
        const SizedBox(height: Space.sm),
        Text(
          'kiv names a habit only after $minGamesForInsights reviewed games.',
          style: muted,
        ),
      ]);
    }

    return ListenableBuilder(
      listenable: focus ?? _noFocus,
      builder: (context, _) {
        final active = focus?.active;
        final resolved =
            focus?.history.lastOrNull?.status == FocusStatus.resolved &&
            active == null;
        final stat = focusStat(ins, focus);
        if (stat == null) {
          final waiting = ins.habits.any(
            (h) => h.evidence(ins.reviewedGames) == Evidence.recurring,
          );
          return panel([
            Text(
              resolved
                  ? '${focus!.history.last.habit.label} is resolved'
                  : waiting
                  ? 'Pick a habit below to focus on'
                  : 'No recurring habit stands out',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              waiting
                  ? 'Open a habit and press Pin as focus.'
                  : 'In ${plural(ins.reviewedGames, 'game')}, none of the checked '
                        'habits is clearly worse than your other moves.',
              style: muted,
            ),
          ]);
        }
        final s = stat;
        final remedies = [
          for (final r in remediesFor(s.habit))
            if (r.kind != RemedyKind.ownDrill) r,
        ];
        final n = s.events.length;
        final title = active != null
            ? (progress?.state == FocusState.improved
                  ? 'Current focus · improving'
                  : 'Current focus')
            : resolved
            ? '${focus!.history.last.habit.label} is resolved. '
                  'Suggested next focus'
            : 'Suggested focus';
        final action = active != null
            ? TextButton(
                onPressed: focus!.drop,
                child: const Text('Switch focus'),
              )
            : focus != null
            ? TextButton(
                onPressed: () => focus!.start(s, ins.reviewedGames),
                child: const Text('Set as focus'),
              )
            : null;
        return panel(title: title, action: action, [
          Text(habitHeadline(s), style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.xs),
          Text(habitRateLine(s), style: tabular(muted)),
          if (active != null) ...[
            const SizedBox(height: Space.md),
            _BeforeAfter(focus: active, progress: progress, stat: s),
          ],
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                onPressed: n == 0
                    ? null
                    : () => InsightsActions.drill(context, s),
                child: const Text('Start 5-minute drill'),
              ),
              if (n > 0)
                TextButton(
                  onPressed: () => onReview(s),
                  child: Text('Review ${plural(n, 'position')}'),
                ),
              for (final r in remedies)
                OutlinedButton(
                  onPressed: () => InsightsActions.remedy(context, s, r),
                  child: Text(r.label),
                ),
            ],
          ),
        ]);
      },
    );
  }
}

/// Stands in for a store that is not there, so the builder has something to
/// listen to.
final _noFocus = ChangeNotifier();

/// Rates compared as bars on one scale, each with its name and percentage.
/// The last row says how far it has moved from the first.
class RateBars extends StatelessWidget {
  const RateBars(this.rows, {super.key, this.labelWidth = 44, this.reference});
  final List<(String label, double rate, Color color)> rows;
  final double labelWidth;

  /// Your rate in other moves, marked on every bar.
  final double? reference;

  @override
  Widget build(BuildContext context) {
    final muted = tabular(
      Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: PlyPalette.of(context).muted),
    );
    // The columns grow with the text size.
    final scale = MediaQuery.textScalerOf(context).scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (label, rate, color)) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : Space.xs),
            child: crowded(context)
                ? _stacked(context, i, muted)
                : Row(
                    children: [
                      SizedBox(
                        width: scale(labelWidth),
                        child: Text(label, style: muted),
                      ),
                      Expanded(
                        child: PlyComparisonBar(
                          fraction: rate,
                          marker: reference,
                          color: color,
                        ),
                      ),
                      SizedBox(
                        width: scale(44),
                        child: Text(
                          pct(rate),
                          textAlign: TextAlign.end,
                          style: muted,
                        ),
                      ),
                      if (rows.length > 1)
                        SizedBox(
                          width: scale(62),
                          child: i == rows.length - 1
                              ? Align(
                                  alignment: Alignment.centerRight,
                                  child: PlyDeltaBadge(
                                    from: rows.first.$2,
                                    to: rate,
                                  ),
                                )
                              : null,
                        ),
                    ],
                  ),
          ),
        if (reference != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(
              'The line is your rate in other moves (${pct(reference!)}).',
              style: muted,
            ),
          ),
      ],
    );
  }

  /// One row with its name and figures above the bar.
  Widget _stacked(BuildContext context, int i, TextStyle? muted) {
    final (label, rate, color) = rows[i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$label ${pct(rate)}', style: muted),
            if (rows.length > 1 && i == rows.length - 1)
              PlyDeltaBadge(from: rows.first.$2, to: rate),
          ],
        ),
        PlyComparisonBar(fraction: rate, marker: reference, color: color),
      ],
    );
  }
}

/// The rate when the focus began against the rate now.
class _BeforeAfter extends StatelessWidget {
  const _BeforeAfter({
    required this.focus,
    required this.progress,
    required this.stat,
  });
  final Focus focus;
  final FocusProgress? progress;
  final HabitStat stat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final now = progress != null && progress!.state != FocusState.gathering
        ? progress!.rate
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RateBars(reference: stat.compN == 0 ? null : stat.compRate, [
          ('Before', focus.baselineRate, p.muted),
          if (now != null) ('Now', now, chartColor(context)),
        ]),
        const SizedBox(height: Space.xs),
        Text(
          progress?.line ??
              '0 of $focusMinGames new games so far · '
                  '${plural(focus.drillsCompleted, 'drill')} done',
          style: muted,
        ),
      ],
    );
  }
}
