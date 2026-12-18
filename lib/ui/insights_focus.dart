import 'package:flutter/material.dart' hide Focus;

import '../analysis/habit_copy.dart';
import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../analysis/review.dart' show MoveClass;
import '../theme/ply_theme.dart';
import '../training/focus_store.dart';
import '../training/remediation.dart';
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';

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

  HabitStat? _find(HabitId h, String key) =>
      ins.habits.where((s) => s.habit == h && s.key == key).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    Widget panel(List<Widget> children, {bool accent = false}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: p.panelBox(
        accent: accent ? classColor(MoveClass.mistake) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );

    if (ins.reviewedGames < minGamesForInsights) {
      return panel([
        Text('Current focus', style: muted),
        const SizedBox(height: Space.xs),
        Text(
          '${ins.reviewedGames} of $minGamesForInsights games reviewed',
          style: tabular(theme.textTheme.titleMedium),
        ),
        const SizedBox(height: Space.sm),
        FlatBar(
          fraction: ins.reviewedGames / minGamesForInsights,
          color: chartColor(context),
        ),
        const SizedBox(height: Space.sm),
        Text(
          'Ply names a habit only after $minGamesForInsights reviewed games.',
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
        HabitStat? stat;
        if (active != null) {
          stat =
              _find(active.habit, active.key) ??
              HabitStat(
                habit: active.habit,
                key: active.key,
                exposed: active.baselineExposure,
                hits: active.baselineHits,
              );
        } else {
          stat = suggestFocus(
            ins.habits,
            ins.reviewedGames,
            skip: focus?.finished ?? const {},
          );
        }
        if (stat == null) {
          final waiting = ins.habits.any(
            (h) => h.evidence(ins.reviewedGames) == Evidence.recurring,
          );
          return panel([
            Text('Current focus', style: muted),
            const SizedBox(height: Space.xs),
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
        return panel([
          Row(
            children: [
              Expanded(
                child: Text(
                  active != null
                      ? (progress?.state == FocusState.improved
                            ? 'Current focus · improving'
                            : 'Current focus')
                      : resolved
                      ? '${focus!.history.last.habit.label} is resolved. '
                            'Suggested next focus'
                      : 'Suggested focus',
                  style: muted,
                ),
              ),
              if (active != null)
                TextButton(
                  onPressed: focus!.drop,
                  child: const Text('Switch focus'),
                )
              else if (focus != null)
                TextButton(
                  onPressed: () => focus!.start(s, ins.reviewedGames),
                  child: const Text('Set as focus'),
                ),
            ],
          ),
          Text(habitHeadline(s), style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.xs),
          Text(habitRateLine(s), style: tabular(muted)),
          if (active != null) ...[
            const SizedBox(height: Space.md),
            _BeforeAfter(focus: active, progress: progress),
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
                child: const Text('Start 5-min Fix Drill'),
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
        ], accent: true);
      },
    );
  }
}

/// Stands in for a store that is not there, so the builder has something to
/// listen to.
final _noFocus = ChangeNotifier();

/// The rate when the focus began against the rate now.
class _BeforeAfter extends StatelessWidget {
  const _BeforeAfter({required this.focus, required this.progress});
  final Focus focus;
  final FocusProgress? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final now = progress != null && progress!.state != FocusState.gathering
        ? progress!.rate
        : null;
    final top = [
      focus.baselineRate,
      now ?? 0,
      0.05,
    ].reduce((a, b) => a > b ? a : b);
    Widget row(String label, double rate, Color color) => Row(
      children: [
        SizedBox(width: 44, child: Text(label, style: muted)),
        Expanded(
          child: FlatBar(fraction: rate / top, color: color),
        ),
        SizedBox(
          width: 44,
          child: Text(pct(rate), textAlign: TextAlign.end, style: muted),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('Before', focus.baselineRate, p.muted),
        if (now != null) ...[
          const SizedBox(height: Space.xs),
          row('Now', now, chartColor(context)),
        ],
        const SizedBox(height: Space.xs),
        Text(
          progress?.line ??
              '${focus.habit.label}: ${pct(focus.baselineRate)} · '
                  '${plural(focus.drillsCompleted, 'drill')} done · '
                  '0 of $focusMinGames new games so far',
          style: muted,
        ),
      ],
    );
  }
}
