import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Chess, Setup, Side;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart';
import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../analysis/review.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../training/focus_store.dart';
import '../training/remediation.dart';
import 'habit_drill_screen.dart' show openHabitDrill;
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';
import 'services.dart';

String habitKeyOf(HabitStat s) => '${s.habit.name}|${s.key}';

/// The habits the games show clearly, one scannable row each, and the ones
/// still short of data folded away below.
class HabitsSection extends StatelessWidget {
  const HabitsSection({
    super.key,
    required this.ins,
    required this.focus,
    required this.expanded,
    required this.onToggle,
    required this.rowKeys,
  });

  final Insights ins;
  final FocusStore? focus;

  /// The row opened (see [habitKeyOf]); null when all are closed.
  final String? expanded;
  final void Function(String) onToggle;

  /// Lets the screen scroll to a row.
  final Map<String, GlobalKey> rowKeys;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: PlyPalette.of(context).muted,
    );
    final n = ins.reviewedGames;
    final recurring = [
      for (final s in ins.habits)
        if (s.evidence(n) == Evidence.recurring) s,
    ]..sort((a, b) => _excess(b).compareTo(_excess(a)));
    final gathering = [
      for (final s in ins.habits)
        if (s.evidence(n) == Evidence.insufficient) s,
    ];
    final checked = ins.habits.length - recurring.length - gathering.length;
    final ceiling = barCeiling([
      for (final s in recurring) ...[s.rate, s.compRate],
    ]);
    return InsightsSection(
      title: 'Detected habits',
      about:
          'Each habit compares your moves in one situation with your other '
          'moves. It is named only when it is clearly higher, in at least '
          '$minGamesForPattern games.',
      trailing: Text(
        recurring.isEmpty ? '' : '${recurring.length} recurring',
        style: tabular(muted),
      ),
      children: [
        if (recurring.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Text(
              n < minGamesForInsights
                  ? 'Habits are judged after $minGamesForInsights reviewed '
                        'games.'
                  : 'No habit is clearly worse than your other moves yet.',
              style: muted,
            ),
          ),
        if (recurring.isNotEmpty) _HabitScale(ceiling),
        for (final s in recurring) ...[
          const Hairline(),
          HabitRow(
            key: rowKeys.putIfAbsent(habitKeyOf(s), GlobalKey.new),
            stat: s,
            ceiling: ceiling,
            focus: focus,
            reviewedGames: ins.reviewedGames,
            open: expanded == habitKeyOf(s),
            onToggle: () => onToggle(habitKeyOf(s)),
          ),
        ],
        const Hairline(),
        if (checked > 0)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              '${plural(checked, 'habit')} checked with enough data and in '
              'line with your other moves.',
              style: tabular(muted),
            ),
          ),
        if (gathering.isNotEmpty) GatheringList(stats: gathering, ins: ins),
      ],
    );
  }

  /// Errors beyond what the comparison rate would give: the habit's cost.
  static double _excess(HabitStat s) => s.hits - s.exposed * s.compRate;
}

/// The columns of a habit row after its name, which the scale above the bars
/// lines up with.
abstract final class _HabitColumns {
  static const bar = 200.0, delta = 72.0, rates = 96.0, games = 70.0;
  static double fix(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(24) + 24;

  /// Whether a row of [width] has room for the bar.
  static bool wide(BuildContext context, double width) =>
      width >= MediaQuery.textScalerOf(context).scale(640);
}

/// What the habit bars' tracks stand for, once, above their column.
class _HabitScale extends StatelessWidget {
  const _HabitScale(this.ceiling);
  final double ceiling;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale;
    return LayoutBuilder(
      builder: (context, c) => !_HabitColumns.wide(context, c.maxWidth)
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: _HabitColumns.bar,
                    child: Text(
                      scaleLabel(ceiling),
                      textAlign: TextAlign.end,
                      style: tabular(
                        Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: PlyPalette.of(context).muted),
                      ),
                    ),
                  ),
                  SizedBox(
                    width:
                        scale(_HabitColumns.delta) +
                        scale(_HabitColumns.rates) +
                        scale(_HabitColumns.games) +
                        Space.md +
                        _HabitColumns.fix(context),
                  ),
                ],
              ),
            ),
    );
  }
}

/// One habit: name, your rate against your other moves, games, and Fix.
class HabitRow extends StatelessWidget {
  const HabitRow({
    super.key,
    required this.stat,
    required this.focus,
    required this.reviewedGames,
    required this.open,
    required this.onToggle,
    this.ceiling = 1,
  });
  final HabitStat stat;

  /// What a full track stands for, the same in every row.
  final double ceiling;
  final FocusStore? focus;
  final int reviewedGames;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final numbers = tabular(theme.textTheme.bodySmall);
    final scale = MediaQuery.textScalerOf(context).scale;
    return Material(
      color: open ? p.card : Colors.transparent,
      borderRadius: BorderRadius.circular(PlyCorners.of(context).control),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(PlyCorners.of(context).control),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 0, 6),
              child: LayoutBuilder(
                builder: (context, c) {
                  // Narrow: the name has a line of its own, the numbers go
                  // below it. The columns grow with the text size.
                  final wide = _HabitColumns.wide(context, c.maxWidth + 4);
                  final narrow = c.maxWidth < scale(400);
                  final name = Text(
                    habitTitle(stat),
                    maxLines: narrow ? null : 1,
                    overflow: narrow ? null : TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  );
                  final rates = '${pct(stat.rate)} vs ${pct(stat.compRate)}';
                  final games = plural(stat.games, 'game');
                  return Row(
                    children: [
                      Icon(
                        open ? Icons.expand_more : Icons.chevron_right,
                        size: 18,
                        color: p.muted,
                      ),
                      const SizedBox(width: Space.xs),
                      Expanded(
                        child: narrow
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: Space.xs,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    name,
                                    Text(
                                      '$rates · $games',
                                      style: numbers?.copyWith(color: p.muted),
                                    ),
                                  ],
                                ),
                              )
                            : name,
                      ),
                      if (wide) ...[
                        SizedBox(
                          width: _HabitColumns.bar,
                          child: PlyComparisonBar(
                            fraction: stat.rate,
                            marker: stat.compRate,
                            ceiling: ceiling,
                            color: classColor(context, MoveClass.mistake),
                          ),
                        ),
                        SizedBox(
                          width: scale(_HabitColumns.delta),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: PlyDeltaBadge(
                              from: stat.compRate,
                              to: stat.rate,
                            ),
                          ),
                        ),
                      ],
                      if (!narrow) ...[
                        SizedBox(
                          width: scale(_HabitColumns.rates),
                          child: Text(
                            rates,
                            textAlign: TextAlign.end,
                            style: numbers,
                          ),
                        ),
                        SizedBox(
                          width: scale(_HabitColumns.games),
                          child: Text(
                            games,
                            textAlign: TextAlign.end,
                            style: numbers?.copyWith(color: p.muted),
                          ),
                        ),
                      ],
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: _HabitColumns.fix(context),
                        child: OutlinedButton(
                          style: compactButton(context),
                          onPressed: () => InsightsActions.drill(context, stat),
                          child: const Text('Fix'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (open)
            _Expanded(stat: stat, focus: focus, reviewedGames: reviewedGames),
        ],
      ),
    );
  }
}

class _Expanded extends StatelessWidget {
  const _Expanded({
    required this.stat,
    required this.focus,
    required this.reviewedGames,
  });
  final HabitStat stat;
  final FocusStore? focus;
  final int reviewedGames;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final snaps = InsightsActions.positions(s, stat, limit: 4);
    final drillN = InsightsActions.deck(s, stat).pick(12).length;
    final remedies = [
      for (final r in remediesFor(stat.habit))
        if (r.kind != RemedyKind.ownDrill) r,
    ];
    final pinned = focus?.active;
    final isFocus =
        pinned != null && pinned.habit == stat.habit && pinned.key == stat.key;
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, Space.xs, Space.md, Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(habitRateLine(stat), style: tabular(theme.textTheme.bodySmall)),
          const SizedBox(height: Space.xs),
          Text(habitExplain(stat), style: muted),
          if (snaps.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final pos in snaps)
                  PositionCard(
                    position: Chess.fromSetup(Setup.parseFen(pos.fen)),
                    lastMove: s.store
                        .byId(pos.gameId)
                        ?.game
                        .lastMoveAt(pos.ply),
                    onPractice: () => openHabitDrill(context, [pos]),
                    title:
                        '${Setup.parseFen(pos.fen).fullmoves}'
                        '${pos.side == Side.white ? '.' : '…'} ${pos.playedSan}',
                    subtitle: s.store.byId(pos.gameId)?.versus ?? '',
                    onTap: () =>
                        InsightsActions.open(context, pos.gameId, pos.ply),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonal(
                onPressed: drillN == 0
                    ? null
                    : () => InsightsActions.drill(context, stat, limit: drillN),
                child: Text('Drill ${plural(drillN, 'position')}'),
              ),
              for (final r in remedies)
                OutlinedButton(
                  onPressed: () => InsightsActions.remedy(context, stat, r),
                  child: Text(r.label),
                ),
              if (focus != null && !isFocus)
                TextButton(
                  onPressed: () => focus!.start(stat, reviewedGames),
                  child: const Text('Pin as focus'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How far a habit is from having enough data, in words and a fraction.
({double fraction, String text}) gatherProgress(
  HabitStat s,
  int reviewedGames,
  int clockGames,
) {
  final h = s.habit;
  if (reviewedGames < minGamesForInsights) {
    return (
      fraction: reviewedGames / minGamesForInsights,
      text: '$reviewedGames / $minGamesForInsights games',
    );
  }
  if (h.needsClocks && clockGames == 0) {
    return (fraction: 0, text: 'needs clock times');
  }
  if (s.exposed < h.minExposed) {
    return (
      fraction: s.exposed / h.minExposed,
      text:
          '${s.exposed} / ${h.minExposed} ${h == HabitId.colourGap ? 'moves' : 'positions'}',
    );
  }
  if (s.compN < h.minComparison) {
    return (
      fraction: s.compN / h.minComparison,
      text: 'comparison ${s.compN} / ${h.minComparison} moves',
    );
  }
  final g = math.min(s.exposedGames, s.compGames);
  return (fraction: g / 8, text: '$g / 8 games');
}

/// "Still gathering data (N)": habits without enough evidence, folded away.
class GatheringList extends StatefulWidget {
  const GatheringList({super.key, required this.stats, required this.ins});
  final List<HabitStat> stats;
  final Insights ins;

  @override
  State<GatheringList> createState() => _GatheringListState();
}

class _GatheringListState extends State<GatheringList> {
  bool _open = false;
  static const _shown = 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    // Habits with something observed first.
    final stats = [...widget.stats]
      ..sort((a, b) => b.exposed.compareTo(a.exposed));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(PlyCorners.of(context).control),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: Space.sm,
              horizontal: 4,
            ),
            child: Row(
              children: [
                Icon(
                  _open ? Icons.expand_more : Icons.chevron_right,
                  size: 18,
                  color: p.muted,
                ),
                const SizedBox(width: Space.xs),
                Text(
                  'Still gathering data (${widget.stats.length})',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[
          for (final s in stats.take(_shown)) _gatheringRow(s, theme, muted),
          if (stats.length > _shown)
            Padding(
              padding: const EdgeInsets.only(left: 26, top: Space.xs),
              child: Text('and ${stats.length - _shown} more', style: muted),
            ),
        ],
      ],
    );
  }

  Widget _gatheringRow(HabitStat s, ThemeData theme, TextStyle? muted) {
    final g = gatherProgress(
      s,
      widget.ins.reviewedGames,
      widget.ins.clockGames,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 3, 4, 3),
      child: LayoutBuilder(
        builder: (context, c) {
          // Narrow: the name has a line of its own, as in [HabitRow].
          final narrow =
              c.maxWidth < MediaQuery.textScalerOf(context).scale(374);
          final name = Text(
            habitTitle(s),
            maxLines: narrow ? null : 1,
            overflow: narrow ? null : TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          );
          final bar = SizedBox(
            width: 96,
            child: PlyComparisonBar(
              fraction: g.fraction,
              color: chartColor(context),
            ),
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                name,
                Row(
                  children: [
                    bar,
                    const SizedBox(width: Space.sm),
                    Expanded(child: Text(g.text, style: muted)),
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: name),
              bar,
              SizedBox(
                width: 150,
                child: Text(g.text, textAlign: TextAlign.end, style: muted),
              ),
            ],
          );
        },
      ),
    );
  }
}
