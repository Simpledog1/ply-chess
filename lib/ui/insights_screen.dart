import 'package:flutter/material.dart';

import '../analysis/insights.dart';
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../training/weakness_themes.dart';
import 'insights_setup.dart';
import 'training/training_screen.dart';
import 'services.dart';
import 'theme.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.store,
        s.settings,
        s.analysis.bookLoaded,
      ]),
      builder: (context, _) {
        final ins = Insights.compute(
          s.store.games,
          s.settings.thresholds,
          options: s.settings.classOptions,
          book: s.analysis.book,
        );
        final theme = Theme.of(context);
        final muted = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
        final p = PlyPalette.of(context);
        final progress = _Section('Accuracy over time', [
          if (ins.trend.length >= 2)
            SizedBox(
              height: 110,
              width: double.infinity,
              child: CustomPaint(
                painter: _Sparkline(
                  ins.trend.map((t) => t.$2).toList(),
                  theme.colorScheme.primary,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Builder(
            builder: (_) {
              final (recent, prev) = ins.recentVsPrevious;
              if (recent == null || prev == null) {
                return Text(
                  'Review more than 10 games to compare recent and earlier accuracy.',
                  style: muted,
                );
              }
              final diff = recent - prev;
              return Text(
                'Last 10 games: ${recent.toStringAsFixed(1)}% · previous 10: ${prev.toStringAsFixed(1)}% '
                '(${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)})',
              );
            },
          ),
        ]);
        final phases = _Section('Accuracy by phase', [
          for (final ph in Phase.values)
            _Bar(
              label: ph.name[0].toUpperCase() + ph.name.substring(1),
              fraction: (ins.phaseAccuracy[ph] ?? 0) / 100,
              value: ins.phaseAccuracy[ph] == null
                  ? '–'
                  : '${ins.phaseAccuracy[ph]!.toStringAsFixed(1)}%',
              note: '${ins.phaseMoves[ph]} moves',
              color: theme.colorScheme.primary,
            ),
          Text(
            'Phases are estimated: opening = first 10 moves, endgame = at most 6 pieces besides kings and pawns.',
            style: muted,
          ),
        ]);
        final lessons = ins.lessons.entries.toList()
          ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
        final learning = _Section('Learning points across games', [
          Text(
            'From ${ins.reviewedGames} reviewed game(s). Marked recurring only '
            'when seen in $minGamesForPattern+ games out of '
            '$minGamesForInsights+ reviewed.',
            style: muted,
          ),
          const SizedBox(height: 6),
          if (lessons.isEmpty) Text('None yet.', style: muted),
          for (final e in lessons)
            _Bar(
              label: e.key.label,
              fraction: ins.reviewedGames == 0
                  ? 0
                  : e.value.$2 / ins.reviewedGames,
              value: ins.isRecurring(e.key) ? 'Recurring' : '',
              note: '${e.value.$1}× in ${e.value.$2} game(s)',
              color: ins.isRecurring(e.key)
                  ? classColor(MoveClass.mistake)
                  : p.muted,
            ),
        ]);
        final weaknesses = _Section('Possible weaknesses', [
          Text(
            ins.reviewedGames < minGamesForInsights
                ? 'Patterns need at least $minGamesForInsights reviewed games; you have ${ins.reviewedGames}.'
                : ins.reviewedGames < 10
                ? 'Based on ${ins.reviewedGames} games — treat these as tentative.'
                : 'Based on ${ins.reviewedGames} reviewed games.',
            style: muted,
          ),
          const SizedBox(height: 6),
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
          for (final m in ins.missedTactics.take(20))
            Material(
              color: Colors.transparent,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: ClassBadge(m.review.cls, size: 26),
                title: Text(
                  '${m.game.title} · move ${m.game.game.positionAt(m.review.ply).fullmoves}',
                ),
                subtitle: Text(
                  'Find the better move (${m.review.mover.label} to play)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => s.open(m.game, atPly: m.review.ply),
              ),
            ),
        ]);
        final pinned = _Section('Positions to revisit', [
          if (s.store.positions.isEmpty)
            Text(
              'Pin positions from the Analyze screen menu or from a reviewed mistake.',
              style: muted,
            ),
          for (final pos in s.store.positions.reversed)
            Material(
              color: Colors.transparent,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(pos.note.isEmpty ? 'Position' : pos.note),
                subtitle: Text(
                  pos.fen,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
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
                    s.tab.value = 0;
                  }
                },
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close),
                  onPressed: () => s.store.removePosition(pos.id),
                ),
              ),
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
                          pair(tactics, pinned),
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
      padding: const EdgeInsets.all(18),
      decoration: p.cardBox(accent: color),
      child: Row(
        children: [
          Icon(icon, size: 36, color: color),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(text, style: theme.textTheme.bodyMedium),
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
    final n = ins.reviewedGames;
    String perGame(MoveClass c) => (ins.count(c) / n).toStringAsFixed(1);
    Widget tile(String value, String label, {Color? color, Widget? extra}) =>
        Container(
          width: 160,
          height: 96,
          padding: const EdgeInsets.all(12),
          decoration: p.cardBox(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: p.muted),
              ),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              ?extra,
            ],
          ),
        );
    final w = ins.results['win']!,
        d = ins.results['draw']!,
        l = ins.results['loss']!;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        tile('$n', 'Reviewed games'),
        tile(
          ins.averageAccuracy == null
              ? '–'
              : '${ins.averageAccuracy!.toStringAsFixed(1)}%',
          'Average accuracy',
        ),
        tile(
          '$w / $d / $l',
          'Wins / draws / losses',
          extra: w + d + l == 0
              ? null
              : ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 6,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (w > 0)
                          Expanded(
                            flex: w,
                            child: ColoredBox(
                              color: classColor(MoveClass.best),
                            ),
                          ),
                        if (d > 0)
                          Expanded(
                            flex: d,
                            child: ColoredBox(color: p.muted),
                          ),
                        if (l > 0)
                          Expanded(
                            flex: l,
                            child: ColoredBox(
                              color: classColor(MoveClass.blunder),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        for (final c in [
          (MoveClass.inaccuracy, 'Inaccuracies per game'),
          (MoveClass.mistake, 'Mistakes per game'),
          (MoveClass.blunder, 'Blunders per game'),
        ])
          tile(perGame(c.$1), c.$2, color: classColor(c.$1)),
      ],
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
              height: 8,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.input,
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
      s.tab.value = 1;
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
      s.tab.value = 1;
      return;
    }
    final criteria = criteriaForWeakness(w.title, prof.estimate);
    if (criteria == null) return;
    openCustomCollection(
      context,
      initial: criteria,
      onCreated: () => s.tab.value = 1,
    );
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
            Row(
              children: [
                Expanded(
                  child: Text(w.title, style: theme.textTheme.titleSmall),
                ),
                Text(
                  ev.label,
                  style: theme.textTheme.labelSmall?.copyWith(color: p.muted),
                ),
              ],
            ),
            Text(
              '${w.sample} relevant moves so far (need $minSampleMoves).',
              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ] else ...[
            _Bar(
              label: w.title,
              fraction: w.rate / scale,
              marker: w.baselineRate / scale,
              value: ev.label,
              note: '',
              color: color,
            ),
            Text(
              '${w.occurrences} of ${w.sample} moves ($rate%) in ${w.games} '
              'games · your general rate $base% (the line)',
              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
          Text(w.description, style: theme.textTheme.bodySmall),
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
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: PlyPalette.of(context).cardBox(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );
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

class _Sparkline extends CustomPainter {
  _Sparkline(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = values.reduce((a, b) => a < b ? a : b) - 2;
    final hi = values.reduce((a, b) => a > b ? a : b) + 2;
    double x(int i) => size.width * i / (values.length - 1);
    double y(double v) => size.height * (1 - (v - lo) / (hi - lo));
    final p = Path()..moveTo(0, y(values.first));
    for (var i = 1; i < values.length; i++) {
      p.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(
        Offset(x(i), y(values[i])),
        2.5,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Sparkline old) => old.values != values;
}
