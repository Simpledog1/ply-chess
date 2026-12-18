import 'package:flutter/material.dart';

import 'package:dartchess/dartchess.dart' show Position;

import '../analysis/insights.dart';
import '../analysis/insights_controller.dart';
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../training/weakness_themes.dart';
import 'insights_charts.dart';
import 'insights_setup.dart';
import 'training/training_screen.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final _ctl = InsightsController(cache: sharedInsightsCache);
  Listenable? _inputs;

  void _refresh() {
    final s = Services.of(context);
    _ctl.refresh(
      s.store.games,
      s.settings.thresholds,
      options: s.settings.classOptions,
      book: s.analysis.book,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inputs != null) return;
    final s = Services.of(context);
    _inputs = Listenable.merge([s.store, s.settings, s.analysis.bookLoaded])
      ..addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    _inputs?.removeListener(_refresh);
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.store,
        s.settings,
        s.analysis.bookLoaded,
        _ctl,
      ]),
      builder: (context, _) {
        final ins = _ctl.insights;
        if (ins == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final theme = Theme.of(context);
        final muted = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
        final p = PlyPalette.of(context);
        final (recent, prev) = ins.recentVsPrevious;
        final progress = _Section(
          'Accuracy over time',
          about: recent == null
              ? 'Review more than 10 games to compare recent and earlier '
                    'accuracy.'
              : null,
          [
            if (ins.trend.length >= 2)
              TrendChart(ins.trend)
            else
              Text('Review one more game to see a trend.', style: muted),
            if (recent != null && prev != null) ...[
              const SizedBox(height: Space.sm),
              Text(
                'Last 10 games ${recent.toStringAsFixed(1)}% · previous 10 '
                '${prev.toStringAsFixed(1)}% '
                '(${recent >= prev ? '+' : ''}'
                '${(recent - prev).toStringAsFixed(1)})',
                style: muted,
              ),
            ],
          ],
        );
        const phasesNote =
            'Phases are estimated: opening = first 10 moves, endgame = at '
            'most 6 pieces besides kings and pawns.';
        final phases = _Section('Accuracy by phase', about: phasesNote, [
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
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        ph.name[0].toUpperCase() + ph.name.substring(1),
                        style: theme.textTheme.titleSmall,
                      ),
                      Text('${ins.phaseMoves[ph]} moves', style: muted),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
        ]);
        final lessons = ins.lessons.entries.toList()
          ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
        final learning = _Section(
          'Learning points across games',
          about:
              'From ${ins.reviewedGames} reviewed game(s). Marked recurring only '
              'when seen in $minGamesForPattern+ games out of '
              '$minGamesForInsights+ reviewed.',
          [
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
                            ? classColor(MoveClass.mistake)
                                  .withValues(alpha: 0.18)
                            : p.raised,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${e.value.$1}×',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: _Bar(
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
        final weaknesses = _Section('Possible weaknesses', [
          if (ins.reviewedGames < minGamesForInsights)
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
                        color: i < ins.reviewedGames
                            ? chartColor(context)
                            : p.raised,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: Space.xs),
                  Text(
                    '${ins.reviewedGames} of $minGamesForInsights games for a '
                    'verdict',
                    style: muted,
                  ),
                ],
              ),
            )
          else if (ins.reviewedGames < 10)
            Text('${ins.reviewedGames} games: still tentative.', style: muted),
          for (final w
              in [...ins.weaknesses]..sort(
                (a, b) => b
                    .evidence(ins.reviewedGames)
                    .index
                    .compareTo(a.evidence(ins.reviewedGames).index),
              ))
            _WeaknessTile(w, ins.reviewedGames),
        ]);
        final tactics = _Section('Missed tactics to review', [
          if (ins.missedTactics.isEmpty)
            Text('None found in your reviewed games.', style: muted),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final m in ins.missedTactics.take(20))
                PositionCard(
                  position: m.game.game.positionAt(m.review.ply),
                  badge: ClassBadge(m.review.cls, size: 18),
                  title:
                      'Move '
                      '${m.game.game.positionAt(m.review.ply).fullmoves}',
                  subtitle: m.game.title,
                  onTap: () => s.open(m.game, atPly: m.review.ply),
                ),
            ],
          ),
        ]);
        Position? fromFen(String fen) {
          try {
            return ChessGame.fromFen(fen).initial;
          } catch (_) {
            return null;
          }
        }

        final pinned = _Section('Positions to revisit', [
          if (s.store.positions.isEmpty)
            Text(
              'Pin positions from the Analyze screen menu or from a reviewed mistake.',
              style: muted,
            ),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final pos in s.store.positions.reversed)
                PositionCard(
                  position: fromFen(pos.fen),
                  title: pos.note.isEmpty ? 'Position' : pos.note,
                  subtitle: fromFen(pos.fen)?.turn == null
                      ? pos.fen
                      : '${fromFen(pos.fen)!.turn.label} to move',
                  onRemove: () => s.store.removePosition(pos.id),
                  onTap: () {
                    final g = pos.gameId == null
                        ? null
                        : s.store.byId(pos.gameId!);
                    if (g != null &&
                        pos.ply != null &&
                        pos.ply! <= g.game.length &&
                        g.game.positionAt(pos.ply!).fen == pos.fen) {
                      s.open(g, atPly: pos.ply!);
                    } else {
                      final game = ChessGame.fromFen(pos.fen);
                      s.analysis.load(game, orientation: game.initial.turn);
                      s.showAnalysis();
                    }
                  },
                ),
            ],
          ),
        ]);
        return Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 860;
                Widget pair(Widget a, Widget b) => wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: a),
                          const SizedBox(width: 12),
                          Expanded(child: b),
                        ],
                      )
                    : Column(children: [a, const SizedBox(height: 12), b]);
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: [
                        if (_ctl.working)
                          const LinearProgressIndicator(minHeight: 2),
                        Text(
                          'Insights',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'What your own reviewed games show.',
                          style: muted,
                        ),
                        const SizedBox(height: 14),
                        if (s.bulk != null)
                          if (ins.reviewedGames < minGamesForInsights)
                            const InsightsSetupCard()
                          else
                            InsightsUpdateRow(reviewedGames: ins.reviewedGames),
                        if (s.bulk != null &&
                            (ins.reviewedGames < minGamesForInsights ||
                                s.settings.profile != null))
                          const SizedBox(height: 12),
                        if (ins.reviewedGames == 0) ...[
                          if (s.bulk == null)
                            _EmptyInsights(
                              hasGames: s.store.games.isNotEmpty,
                              hasNames: s.settings.myNames.isNotEmpty,
                            ),
                          if (s.bulk == null) const SizedBox(height: 12),
                          pinned,
                        ] else ...[
                          _Focus(ins),
                          const SizedBox(height: 12),
                          _Overview(ins),
                          const SizedBox(height: 12),
                          pair(progress, phases),
                          const SizedBox(height: 12),
                          pair(weaknesses, learning),
                          if (ins.openingProblems.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _Section('Openings with repeated early errors', [
                              for (final o in ins.openingProblems)
                                _Row(
                                  o.opening,
                                  '${o.errors} errors',
                                  'in ${o.games} games',
                                ),
                            ]),
                          ],
                          const SizedBox(height: 12),
                          tactics,
                          const SizedBox(height: 12),
                          pinned,
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _EmptyInsights extends StatelessWidget {
  const _EmptyInsights({required this.hasGames, required this.hasNames});
  final bool hasGames, hasNames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Section('No reviewed games yet', [
      const Text(
        'Insights are built only from your own moves in fully reviewed games '
        'that are saved in local history. To get started:\n'
        '1. Turn on local history in Settings → Profiles & privacy.\n'
        '2. On Analyze, load your games and open one.\n'
        '3. Press Analyse game. Repeat for a few games.',
      ),
      if (hasGames && !hasNames) ...[
        const SizedBox(height: 8),
        Text(
          'Tip: add your usernames in Settings so Ply can detect your colour automatically.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    ]);
  }
}

/// One plain sentence about what to work on, built only from the computed
/// statistics.
class _Focus extends StatelessWidget {
  const _Focus(this.ins);
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final recurring =
        ins.weaknesses
            .where((w) => w.evidence(ins.reviewedGames) == Evidence.recurring)
            .toList()
          ..sort((a, b) => b.occurrences.compareTo(a.occurrences));
    final (icon, color, title, text) = ins.reviewedGames < minGamesForInsights
        ? (
            Icons.hourglass_bottom,
            theme.colorScheme.primary,
            'Keep reviewing games',
            'Ply needs ${minGamesForInsights - ins.reviewedGames} more '
                'reviewed game(s) before it calls anything a pattern.',
          )
        : recurring.isEmpty
        ? (
            Icons.thumb_up_alt_outlined,
            classColor(MoveClass.best),
            'No recurring weakness stands out',
            'In ${ins.reviewedGames} games, no area was clearly worse than '
                'your general play.',
          )
        : (
            Icons.flag_outlined,
            classColor(MoveClass.mistake),
            'Work on: ${recurring.first.title}',
            '${recurring.first.occurrences} errors in '
                '${recurring.first.sample} relevant moves '
                '(${(recurring.first.rate * 100).toStringAsFixed(1)}%), against '
                '${(recurring.first.baselineRate * 100).toStringAsFixed(1)}% '
                'in general, across ${recurring.first.games} games.',
          );
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: p.panelBox(accent: color),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(text, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(this.ins);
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
          Text('$count', style: theme.textTheme.titleMedium),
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
            style: theme.textTheme.headlineSmall,
          ),
          Text(label, style: muted),
        ],
      ),
    );

    final accuracyPanel = _Section('Average accuracy', [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Ring(
            parts: [(accuracy ?? 0, chartColor(context))],
            total: 100,
            center: Text(
              accuracy == null ? '–' : '${accuracy.toStringAsFixed(1)}%',
              style: theme.textTheme.titleLarge,
            ),
          ),
          const SizedBox(width: Space.lg),
          Text('$n reviewed\n${n == 1 ? 'game' : 'games'}', style: muted),
        ],
      ),
    ]);

    final resultsPanel = _Section(
      'Results',
      about: 'Score counts a win as 1 and a draw as ½.',
      [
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
                    style: theme.textTheme.titleLarge,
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

    final errorsPanel = _Section('Errors per game', [
      const SizedBox(height: Space.xs),
      Row(
        children: [
          errors(MoveClass.inaccuracy, 'Inaccuracies'),
          errors(MoveClass.mistake, 'Mistakes'),
          errors(MoveClass.blunder, 'Blunders'),
        ],
      ),
    ]);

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

/// A labelled horizontal bar.
class _Bar extends StatelessWidget {
  const _Bar({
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
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, c) => SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.raised,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Container(
                    width: c.maxWidth * fraction.clamp(0, 1),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (marker != null)
                    Positioned(
                      left: (c.maxWidth - 2) * marker!.clamp(0, 1),
                      top: 0,
                      bottom: 0,
                      child: Container(width: 2, color: p.text),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeaknessTile extends StatelessWidget {
  const _WeaknessTile(this.w, this.games);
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

  /// Opens a custom puzzle collection for this weakness.
  void _train(BuildContext context) {
    final s = Services.of(context);
    final t = s.training;
    final prof = t.profile;
    final messenger = ScaffoldMessenger.of(context);
    if (prof == null || !prof.calibrated) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Set up Puzzle Training first, then come back and press Train this.',
          ),
        ),
      );
      s.openTraining();
      return;
    }
    if (t.active != null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Finish your current collection in Training before starting '
            'another.',
          ),
        ),
      );
      s.openTraining();
      return;
    }
    final criteria = criteriaForWeakness(w.title, prof.estimate);
    if (criteria == null) return;
    openCustomCollection(context, initial: criteria, onCreated: s.openTraining);
  }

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
    final rate = (w.rate * 100).toStringAsFixed(1),
        base = (w.baselineRate * 100).toStringAsFixed(1);
    // Bars share one scale: twice the general rate fills the bar.
    final scale = w.baselineRate <= 0 ? 1.0 : w.baselineRate * 2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ev == Evidence.insufficient) ...[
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
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: p.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Tooltip(
              message: w.description,
              child: _Bar(
                label: w.title,
                fraction: w.rate / scale,
                marker: w.baselineRate / scale,
                value: ev.label,
                note: '',
                color: color,
              ),
            ),
            Text(
              '${w.occurrences} of ${w.sample} moves ($rate%) in ${w.games} '
              'games · your general rate $base% (the line)',
              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
          if (ev == Evidence.recurring && themesForWeakness(w.title).isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _train(context),
                icon: const Icon(Icons.extension_outlined, size: 18),
                label: const Text('Train this'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.about});
  final String title;
  final List<Widget> children;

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
          about == null ? heading : Tooltip(message: about!, child: heading),
          const SizedBox(height: Space.sm),
          ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.a, this.b, this.c);
  final String a, b, c;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(a)),
        Text(b, style: const TextStyle(fontWeight: FontWeight.w700)),
        SizedBox(
          width: 90,
          child: Text(
            c,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
}
