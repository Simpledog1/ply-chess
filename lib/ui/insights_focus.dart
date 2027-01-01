import 'package:flutter/material.dart' hide Focus;

import '../analysis/habit_copy.dart';
import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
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
    // The label is quiet, unless it names the habit: the habit's own sentence
    // is the headline.
    Widget panel(
      List<Widget> children, {
      String title = 'Current focus',
      bool named = false,
      Widget? trailing,
      TextButton? action,
    }) => InsightsSection(
      title: title,
      titleStyle: named ? null : muted,
      trailing: trailing,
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
            ? 'Current focus · ${habitTitle(s)}'
            : resolved
            ? '${focus!.history.last.habit.label} is resolved. '
                  'Suggested next focus'
            : 'Suggested focus';
        final action = active != null
            ? TextButton(
                style: linkButton(context),
                onPressed: focus!.drop,
                child: const Text('Switch focus'),
              )
            : focus != null
            ? TextButton(
                style: linkButton(context),
                onPressed: () => focus!.start(s, ins.reviewedGames),
                child: const Text('Set as focus'),
              )
            : null;
        final improving =
            active != null && progress?.state == FocusState.improved;
        return panel(
          title: title,
          named: active != null,
          trailing: improving ? PlyPill('Improving', color: p.green) : null,
          action: action,
          [
            Text(
              habitHeadline(s),
              style: active != null
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.titleMedium,
            ),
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
                  OutlinedButton(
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
          ],
        );
      },
    );
  }
}

/// Stands in for a store that is not there, so the builder has something to
/// listen to.
final _noFocus = ChangeNotifier();

/// What a pinned habit's first bar stands for, on Today and Insights alike:
/// the rate saved when the focus was set, which later games do not change.
const focusStartLabel = 'At focus start';

/// Rates compared as bars on one scale, each with its name and percentage.
/// The last row says how far it has moved from the first; below the bars
/// stand the end of the scale and your rate in other moves.
class RateBars extends StatelessWidget {
  const RateBars(this.rows, {super.key, this.reference, this.narrow = false});
  final List<(String label, double rate, Color color)> rows;

  /// Your rate in other moves, marked on every bar.
  final double? reference;

  /// Whether the card is too narrow for the names beside the bars, which a
  /// small window always is.
  final bool narrow;

  static const _label = 148.0, _value = 40.0, _delta = 72.0;

  @override
  Widget build(BuildContext context) {
    final muted = tabular(
      Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: PlyPalette.of(context).muted),
    );
    // The columns grow with the text size.
    final scale = MediaQuery.textScalerOf(context).scale;
    final stacked = narrow || MediaQuery.sizeOf(context).width < scale(560);
    final ceiling = barCeiling([for (final r in rows) r.$2, ?reference]);
    final foot = PlyBarScale(
      ceiling: ceiling,
      marker: reference,
      markerLabel: reference == null ? '' : '${pct(reference!)} other moves',
    );
    final last = rows.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (label, rate, color)) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(
              top: i == 0
                  ? 0
                  : stacked
                  ? Space.sm
                  : Space.xs,
            ),
            child: _row(
              label: Text(label, style: muted),
              bar: PlyComparisonBar(
                fraction: rate,
                marker: reference,
                ceiling: ceiling,
                color: color,
              ),
              value: Text(
                pct(rate),
                style: i == last
                    ? muted?.copyWith(
                        color: PlyPalette.of(context).text,
                        fontWeight: FontWeight.w600,
                      )
                    : muted,
              ),
              delta: i == last && i > 0
                  ? PlyDeltaBadge(from: rows.first.$2, to: rate)
                  : null,
              stacked: stacked,
              scale: scale,
            ),
          ),
        const SizedBox(height: 2),
        if (stacked)
          foot
        else
          Row(
            children: [
              SizedBox(width: scale(_label)),
              Expanded(child: foot),
              SizedBox(width: scale(_value) + _room(scale)),
            ],
          ),
      ],
    );
  }

  double _room(double Function(double) scale) =>
      rows.length > 1 ? scale(_delta) : 0;

  Widget _row({
    required Widget label,
    required Widget bar,
    required Widget value,
    required Widget? delta,
    required bool stacked,
    required double Function(double) scale,
  }) {
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [label, value, ?delta],
          ),
          const SizedBox(height: 2),
          bar,
        ],
      );
    }
    return Row(
      children: [
        SizedBox(width: scale(_label), child: label),
        Expanded(child: bar),
        SizedBox(
          width: scale(_value),
          child: Align(
            alignment: Alignment.centerRight,
            heightFactor: 1,
            child: value,
          ),
        ),
        if (rows.length > 1)
          SizedBox(
            width: _room(scale),
            child: delta == null
                ? null
                : Align(
                    alignment: Alignment.centerRight,
                    heightFactor: 1,
                    child: delta,
                  ),
          ),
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
          (focusStartLabel, focus.baselineRate, p.muted),
          if (now != null)
            (
              'Since then (${progress!.hits} of ${progress!.exposed})',
              now,
              chartColor(context),
            ),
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
