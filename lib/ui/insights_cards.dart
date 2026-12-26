import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart';
import '../analysis/insights.dart';
import '../analysis/review.dart';
import '../theme/ply_theme.dart';
import '../training/puzzle.dart' show themeName;
import '../training/recommender.dart' show weakThemes;
import '../training/training_stats.dart';
import '../training/weakness_themes.dart';
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';
import 'services.dart';

/// Two sections side by side on a wide window, stacked on a narrow one.
class SidePair extends StatelessWidget {
  const SidePair(this.a, this.b, {super.key});
  final Widget a, b;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth >= 860
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: Space.md),
              Expanded(child: b),
            ],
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

    Widget legend(String label, int count, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(label, style: muted)),
          Text('$count', style: tabular(theme.textTheme.titleMedium)),
        ],
      ),
    );

    Widget errors(MoveClass c, String label) => Expanded(
      child: Column(
        children: [
          ClassBadge(c, size: 28),
          const SizedBox(height: Space.sm),
          Text(
            (ins.count(c) / n).toStringAsFixed(1),
            style: tabular(theme.textTheme.headlineSmall),
          ),
          Text(label, style: muted),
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
            Ring(
              parts: [(accuracy ?? 0, chartColor(context))],
              total: 100,
              center: Text(
                accuracy == null ? '–' : '${accuracy.toStringAsFixed(1)}%',
                style: tabular(theme.textTheme.titleLarge),
              ),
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
        Row(
          children: [
            Ring(
              parts: [
                (w.toDouble(), classColor(MoveClass.best)),
                (d.toDouble(), p.muted),
                (l.toDouble(), classColor(MoveClass.blunder)),
              ],
              total: played.toDouble(),
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    played == 0
                        ? '–'
                        : '${((w + d / 2) / played * 100).round()}%',
                    style: tabular(theme.textTheme.titleLarge),
                  ),
                  Text('score', style: muted),
                ],
              ),
            ),
            const SizedBox(width: Space.xl),
            Expanded(
              child: Column(
                children: [
                  legend('Wins', w, classColor(MoveClass.best)),
                  legend('Draws', d, p.muted),
                  legend('Losses', l, classColor(MoveClass.blunder)),
                ],
              ),
            ),
          ],
        ),
      ],
    );

    final errorsPanel = InsightsSection(
      title: 'Errors per game',
      children: [
        const SizedBox(height: Space.xs),
        Row(
          children: [
            errors(MoveClass.inaccuracy, 'Inaccuracies'),
            errors(MoveClass.mistake, 'Mistakes'),
            errors(MoveClass.blunder, 'Blunders'),
          ],
        ),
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
    return InsightsSection(
      title: 'Accuracy by phase',
      about:
          'Phases are estimated: opening = first 10 moves, endgame = at most '
          '6 pieces besides kings and pawns.',
      children: [
        const SizedBox(height: Space.sm),
        Row(
          children: [
            for (final ph in Phase.values)
              Expanded(
                child: Column(
                  children: [
                    Ring(
                      parts: [
                        (ins.phaseAccuracy[ph] ?? 0, chartColor(context)),
                      ],
                      total: 100,
                      size: 92,
                      center: Text(
                        ins.phaseAccuracy[ph] == null
                            ? '–'
                            : '${ins.phaseAccuracy[ph]!.toStringAsFixed(1)}%',
                        style: tabular(theme.textTheme.titleMedium),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      ph.name[0].toUpperCase() + ph.name.substring(1),
                      style: theme.textTheme.titleSmall,
                    ),
                    Text('${ins.phaseMoves[ph]} moves', style: tabular(muted)),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}

/// A labelled horizontal bar.
class PlyBar extends StatelessWidget {
  const PlyBar({
    super.key,
    required this.label,
    required this.fraction,
    required this.value,
    required this.note,
    required this.color,
    this.marker,
  });

  final String label;
  final double fraction;
  final String value;
  final String note;
  final Color color;

  /// Optional reference line (0–1), e.g. the general rate.
  final double? marker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(value, style: theme.textTheme.labelLarge),
              if (note.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  note,
                  style: tabular(
                    theme.textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          FlatBar(fraction: fraction, marker: marker, color: color),
        ],
      ),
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
                Text(
                  '$games of $minGamesForInsights games for a verdict',
                  style: tabular(muted),
                ),
              ],
            ),
          )
        else if (games < 10)
          Text('$games games: still tentative.', style: muted),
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
      Evidence.recurring => classColor(MoveClass.mistake),
      Evidence.normal => p.muted,
      Evidence.none => classColor(MoveClass.best),
      Evidence.insufficient => theme.colorScheme.outline,
    };
    final rate = pct(w.rate), base = pct(w.baselineRate);
    // Bars share one scale: twice the general rate fills the bar.
    final scale = w.baselineRate <= 0 ? 1.0 : w.baselineRate * 2;
    final small = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final t = Services.of(context).training;
    final puzzles = puzzlesForWeakness(w.title, t.stats.firstExposures);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ev == Evidence.insufficient)
            Tooltip(
              message: w.description,
              child: Row(
                children: [
                  Icon(_icons[w.title], size: 18, color: p.muted),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(w.title, style: theme.textTheme.titleSmall),
                  ),
                  SizedBox(
                    width: 96,
                    child: LinearProgressIndicator(
                      value: (w.sample / minSampleMoves).clamp(0, 1),
                      minHeight: 6,
                      color: chartColor(context),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  SizedBox(
                    width: 76,
                    child: Text(
                      w.sample >= minSampleMoves
                          ? '${w.sample} moves'
                          : '${w.sample}/$minSampleMoves',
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
              child: PlyBar(
                label: w.title,
                fraction: w.rate / scale,
                marker: w.baselineRate / scale,
                value: ev.label,
                note: '',
                color: color,
              ),
            ),
            Text(
              '${w.occurrences} of ${w.sample} moves ($rate) in '
              '${plural(w.games, 'game')} · your rate in other moves $base '
              '(the line)',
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
              child: TextButton.icon(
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
          PlyBar(
            label: themeName(s.theme),
            fraction: s.firstTryRate,
            marker: (all.firstTryRate ?? 0) / 100,
            value: weak.contains(s.theme) ? 'Weak' : '',
            note: '${s.firstTry} of ${s.attempts} · ${pct(s.firstTryRate)}',
            color: weak.contains(s.theme)
                ? classColor(MoveClass.mistake)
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
    final lessons = ins.lessons.entries.toList()
      ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    return InsightsSection(
      title: 'Learning points across games',
      about:
          'From ${ins.reviewedGames} reviewed game(s). Marked recurring only '
          'when seen in $minGamesForPattern+ games out of '
          '$minGamesForInsights+ reviewed.',
      children: [
        if (lessons.isEmpty) Text('None yet.', style: muted),
        for (final e in lessons)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ins.isRecurring(e.key)
                        ? classColor(MoveClass.mistake).withValues(alpha: 0.18)
                        : p.raised,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${e.value.$1}×',
                    style: tabular(theme.textTheme.labelLarge),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: PlyBar(
                    label: e.key.label,
                    fraction: ins.reviewedGames == 0
                        ? 0
                        : e.value.$2 / ins.reviewedGames,
                    value: ins.isRecurring(e.key) ? 'Recurring' : '',
                    note:
                        '${e.value.$2} of ${ins.reviewedGames} '
                        '${ins.reviewedGames == 1 ? 'game' : 'games'}',
                    color: ins.isRecurring(e.key)
                        ? classColor(MoveClass.mistake)
                        : chartColor(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
