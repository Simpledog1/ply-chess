import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart';
import '../analysis/insights.dart';
import '../analysis/review.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../training/puzzle.dart' show themeName;
import '../training/recommender.dart' show weakThemes;
import '../training/training_stats.dart';
import '../training/weakness_themes.dart';
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';
import 'services.dart';

/// Two sections side by side and equally tall on a wide window, stacked on a
/// narrow one.
class SidePair extends StatelessWidget {
  const SidePair(this.a, this.b, {super.key});
  final Widget a, b;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth >= 860
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: a),
                const SizedBox(width: Space.md),
                Expanded(child: b),
              ],
            ),
          )
        : Column(
            children: [
              a,
              const SizedBox(height: Space.md),
              b,
            ],
          ),
  );
}

/// Average accuracy, results and errors per game, as three cards.
class OverviewCards extends StatelessWidget {
  const OverviewCards({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final n = ins.reviewedGames;
    final w = ins.results['win']!,
        d = ins.results['draw']!,
        l = ins.results['loss']!;
    final played = w + d + l;
    final accuracy = ins.averageAccuracy;

    const errorKinds = {
      MoveClass.inaccuracy: 'Inaccuracies',
      MoveClass.mistake: 'Mistakes',
      MoveClass.blunder: 'Blunders',
    };
    Widget errors(MoveClass c, String label) => Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: classColor(context, c).withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: ClassBadge(c, size: 26),
          ),
          const SizedBox(height: Space.sm),
          Text(
            (ins.count(c) / n).toStringAsFixed(1),
            style: tabular(theme.textTheme.headlineSmall),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: muted),
          ),
        ],
      ),
    );

    String side(Side s) {
      final a = ins.byColour[s]!.accuracy;
      return '${s.label} ${a == null ? '–' : '${a.toStringAsFixed(1)}%'}';
    }

    final accuracyPanel = InsightsSection(
      title: 'Average accuracy',
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlyRadialGauge(
              value: (accuracy ?? 0) / 100,
              color: chartColor(context),
              child: PlyFigure(accuracy?.toStringAsFixed(1)),
            ),
            const SizedBox(width: Space.lg),
            Text('$n reviewed\n${n == 1 ? 'game' : 'games'}', style: muted),
          ],
        ),
        const SizedBox(height: Space.sm),
        Center(
          child: Text(
            '${side(Side.white)} · ${side(Side.black)}',
            style: tabular(muted),
          ),
        ),
      ],
    );

    final resultsPanel = InsightsSection(
      title: 'Results',
      about: 'Score counts a win as 1 and a draw as ½.',
      children: [
        PlyDonutChart(
          segments: [
            (
              label: 'Wins',
              value: w,
              color: classColor(context, MoveClass.best),
            ),
            (label: 'Draws', value: d, color: p.muted),
            (
              label: 'Losses',
              value: l,
              color: classColor(context, MoveClass.blunder),
            ),
          ],
          figure: played == 0
              ? null
              : '${((w + d / 2) / played * 100).round()}',
          caption: 'score',
        ),
      ],
    );

    final errorsPanel = InsightsSection(
      title: 'Errors per game',
      children: [
        const SizedBox(height: Space.xs),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final MapEntry(key: c, value: label) in errorKinds.entries)
              errors(c, label),
          ],
        ),
        const SizedBox(height: Space.md),
        PlyShareBar([
          for (final MapEntry(key: c, value: label) in errorKinds.entries)
            (label: label, value: ins.count(c), color: classColor(context, c)),
        ]),
      ],
    );

    final panels = [accuracyPanel, resultsPanel, errorsPanel];
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 800
          ? Column(
              children: [
                for (final (i, panel) in panels.indexed) ...[
                  if (i > 0) const SizedBox(height: Space.md),
                  panel,
                ],
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, panel) in panels.indexed) ...[
                    if (i > 0) const SizedBox(width: Space.md),
                    Expanded(child: panel),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Accuracy game by game.
class TrendSection extends StatelessWidget {
  const TrendSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final muted = tabular(
      Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: PlyPalette.of(context).muted),
    );
    final (recent, prev) = ins.recentVsPrevious;
    return InsightsSection(
      title: 'Accuracy over time',
      about: recent == null
          ? 'Review more than 10 games to compare recent and earlier accuracy.'
          : null,
      children: [
        if (ins.trend.length >= 2)
          TrendChart(ins.trend)
        else
          Text('Review one more game to see a trend.', style: muted),
        if (recent != null && prev != null) ...[
          const SizedBox(height: Space.sm),
          Text(
            'Last 10 games ${recent.toStringAsFixed(1)}% · previous 10 '
            '${prev.toStringAsFixed(1)}% '
            '(${recent >= prev ? '+' : ''}${(recent - prev).toStringAsFixed(1)})',
            style: muted,
          ),
        ],
      ],
    );
  }
}

/// The phases played best and worst, or nulls when too few moves or too small
/// a gap make that a guess.
(Phase?, Phase?) phaseExtremes(
  Map<Phase, double?> accuracy,
  Map<Phase, int> moves,
) {
  final known = [
    for (final ph in Phase.values)
      if (accuracy[ph] != null && (moves[ph] ?? 0) >= minSampleMoves) ph,
  ]..sort((a, b) => accuracy[b]!.compareTo(accuracy[a]!));
  if (known.length < 2 || accuracy[known.first]! - accuracy[known.last]! < 1) {
    return (null, null);
  }
  return (known.first, known.last);
}

/// Accuracy in the opening, middlegame and endgame.
class PhasesSection extends StatelessWidget {
  const PhasesSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: PlyPalette.of(context).muted,
    );
    final (best, worst) = phaseExtremes(ins.phaseAccuracy, ins.phaseMoves);
    return InsightsSection(
      title: 'Accuracy by phase',
      about:
          'Phases are estimated: opening = first 10 moves, endgame = at most '
          '6 pieces besides kings and pawns. Strongest and weakest are named '
          'from $minSampleMoves moves in each, at least a point apart.',
      spread: true,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final ph in Phase.values)
                Expanded(
                  child: Column(
                    children: [
                      PlyRadialGauge(
                        value: (ins.phaseAccuracy[ph] ?? 0) / 100,
                        color: ph == best
                            ? classColor(context, MoveClass.best)
                            : ph == worst
                            ? classColor(context, MoveClass.mistake)
                            : chartColor(context),
                        size: 92,
                        child: PlyFigure(
                          ins.phaseAccuracy[ph]?.toStringAsFixed(1),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      // Shrunk rather than broken when the column is too
                      // narrow for them.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          ph.name[0].toUpperCase() + ph.name.substring(1),
                          maxLines: 1,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${ins.phaseMoves[ph]} moves',
                          maxLines: 1,
                          style: tabular(muted),
                        ),
                      ),
                      if (best != null)
                        Text(
                          ph == best
                              ? 'Strongest'
                              : ph == worst
                              ? 'Weakest'
                              : '',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: classInk(
                              context,
                              ph == best ? MoveClass.best : MoveClass.mistake,
                            ),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // Below the rings, so they end up in the middle.
        const SizedBox(height: Space.sm),
      ],
    );
  }
}

/// The six broad areas, each against your play elsewhere.
class WeaknessesSection extends StatelessWidget {
  const WeaknessesSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final games = ins.reviewedGames;
    return InsightsSection(
      title: 'Possible weaknesses',
      about:
          'Each area is compared with your moves outside it, counting the '
          'same kind of error. It is called recurring only when clearly '
          'higher, in at least $minGamesForPattern games.',
      children: [
        if (games < minGamesForInsights)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Row(
              children: [
                for (var i = 0; i < minGamesForInsights; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: Space.xs),
                    decoration: BoxDecoration(
                      color: i < games ? chartColor(context) : p.raised,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: Space.xs),
                Expanded(
                  child: Text(
                    '$games of $minGamesForInsights games for a verdict',
                    style: tabular(muted),
                  ),
                ),
              ],
            ),
          )
        else if (games < 10)
          Text('$games games: still tentative.', style: muted),
        if (ins.weaknesses.any(
          (w) => w.evidence(games) != Evidence.insufficient,
        ))
          Text('The line is your rate in other moves.', style: muted),
        for (final w
            in [...ins.weaknesses]..sort(
              (a, b) =>
                  b.evidence(games).index.compareTo(a.evidence(games).index),
            ))
          WeaknessTile(w, games),
      ],
    );
  }
}

class WeaknessTile extends StatelessWidget {
  const WeaknessTile(this.w, this.games, {super.key});
  final WeaknessStat w;
  final int games;

  static const _icons = {
    'Tactics': Icons.bolt,
    'Defence': Icons.shield_outlined,
    'Converting advantages': Icons.trending_up,
    'Opening': Icons.menu_book_outlined,
    'Quiet middlegames': Icons.balance,
    'Endgame': Icons.flag_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final ev = w.evidence(games);
    final color = switch (ev) {
      Evidence.recurring => classColor(context, MoveClass.mistake),
      Evidence.normal => p.muted,
      Evidence.none => classColor(context, MoveClass.best),
      Evidence.insufficient => theme.colorScheme.outline,
    };
    final rate = pct(w.rate), base = pct(w.baselineRate);
    final small = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final t = Services.of(context).training;
    final puzzles = puzzlesForWeakness(w.title, t.stats.firstExposures);
    final title = Text(w.title, style: theme.textTheme.titleSmall);
    final bar = SizedBox(
      width: 96,
      child: LinearProgressIndicator(
        value: (w.sample / minSampleMoves).clamp(0, 1),
        minHeight: 6,
        color: chartColor(context),
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final sample = w.sample >= minSampleMoves
        ? '${w.sample} moves'
        : '${w.sample}/$minSampleMoves';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ev == Evidence.insufficient)
            Tooltip(
              message: w.description,
              child: crowded(context)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title,
                        Row(
                          children: [
                            bar,
                            const SizedBox(width: Space.sm),
                            Expanded(child: Text(sample, style: small)),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Icon(_icons[w.title], size: 18, color: p.muted),
                        const SizedBox(width: Space.md),
                        Expanded(child: title),
                        bar,
                        SizedBox(
                          width: 76,
                          child: Text(
                            sample,
                            textAlign: TextAlign.end,
                            style: small,
                          ),
                        ),
                      ],
                    ),
            )
          else ...[
            Tooltip(
              message: w.description,
              child: PlyComparisonBar(
                label: w.title,
                fraction: w.rate,
                marker: w.baselineRate,
                value: ev.label,
                color: color,
              ),
            ),
            Text(
              '${w.occurrences} of ${w.sample} moves ($rate) in '
              '${plural(w.games, 'game')} · other moves $base',
              style: small,
            ),
          ],
          if (puzzles.attempted >= t.config.minThemeAttempts)
            Text(
              'In puzzles: ${puzzles.firstTry} of ${puzzles.attempted} solved '
              'first try (${puzzles.firstTryRate!.round()}%)',
              style: small,
            ),
          if (ev == Evidence.recurring && themesForWeakness(w.title).isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => InsightsActions.trainThemes(
                  context,
                  themesForWeakness(w.title),
                ),
                icon: const Icon(Icons.extension_outlined, size: 18),
                label: const Text('Train this'),
              ),
            ),
        ],
      ),
    );
  }
}

/// How each puzzle theme goes the first time a puzzle is seen, worst first.
class PuzzleThemesSection extends StatelessWidget {
  const PuzzleThemesSection({super.key});

  static const _shown = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final t = Services.of(context).training;
    final first = t.stats.firstExposures;
    final min = t.config.minThemeAttempts;
    final all = AttemptSummary(first);
    final weak = weakThemes(first, config: t.config);
    final themes = [
      for (final s in t.stats.firstExposureThemes.values)
        if (s.attempts >= min) s,
    ]..sort((a, b) => a.firstTryRate.compareTo(b.firstTryRate));
    return InsightsSection(
      title: 'Puzzle themes',
      about:
          'How often you solve each theme first try, the first time you see a '
          'puzzle: your level test, cycle 1 of every collection and your own '
          'blunders. The line is your rate over all of them. A theme needs '
          '$min puzzles, and is called weak when clearly below that rate.',
      children: [
        Text(
          '${all.firstTry} of ${plural(all.attempted, 'puzzle')} solved first '
          'try (${(all.firstTryRate ?? 0).round()}%)',
          style: tabular(muted),
        ),
        if (themes.isEmpty)
          Text('No theme has $min puzzles yet.', style: muted),
        for (final s in themes.take(_shown)) ...[
          PlyComparisonBar(
            label: themeName(s.theme),
            fraction: s.firstTryRate,
            marker: (all.firstTryRate ?? 0) / 100,
            value: weak.contains(s.theme) ? 'Weak' : '',
            note: '${s.firstTry} of ${s.attempts} · ${pct(s.firstTryRate)}',
            color: weak.contains(s.theme)
                ? classColor(context, MoveClass.mistake)
                : chartColor(context),
          ),
          if (weak.contains(s.theme))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    InsightsActions.trainThemes(context, {s.theme}),
                icon: const Icon(Icons.extension_outlined, size: 18),
                label: Text('Train ${themeName(s.theme).toLowerCase()}'),
              ),
            ),
        ],
      ],
    );
  }
}

/// Learning points across games, with a bar for how many games had each.
class LearningSection extends StatelessWidget {
  const LearningSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final scale = MediaQuery.textScalerOf(context).scale;
    final lessons = ins.lessons.entries.toList()
      ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    return InsightsSection(
      title: 'Learning points across games',
      about:
          'From ${plural(ins.reviewedGames, 'reviewed game')}. Marked recurring only '
          'when seen in $minGamesForPattern+ games out of '
          '$minGamesForInsights+ reviewed.',
      // A few rows would drift apart.
      spread: lessons.length >= 6,
      children: [
        if (lessons.isEmpty) Text('None yet.', style: muted),
        for (final e in lessons)
          HoverRegion(
            builder: (context, hovered) => Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              decoration: BoxDecoration(
                color: hovered ? p.text.withValues(alpha: 0.05) : null,
                borderRadius: BorderRadius.circular(controlRadius),
              ),
              child: Row(
                children: [
                  Container(
                    width: math.max(44, scale(32)),
                    height: math.max(24, scale(20)),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ins.isRecurring(e.key)
                          ? classColor(
                              context,
                              MoveClass.mistake,
                            ).withValues(alpha: 0.18)
                          : p.raised,
                      borderRadius: BorderRadius.circular(
                        math.max(12, scale(10)),
                      ),
                    ),
                    child: Text(
                      '${e.value.$1}×',
                      style: tabular(theme.textTheme.labelLarge),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: PlyComparisonBar(
                      label: e.key.label,
                      fraction: ins.reviewedGames == 0
                          ? 0
                          : e.value.$2 / ins.reviewedGames,
                      value: ins.isRecurring(e.key) ? 'Recurring' : '',
                      note:
                          '${e.value.$2} of ${ins.reviewedGames} '
                          '${ins.reviewedGames == 1 ? 'game' : 'games'}',
                      color: ins.isRecurring(e.key)
                          ? classColor(context, MoveClass.mistake)
                          : chartColor(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
