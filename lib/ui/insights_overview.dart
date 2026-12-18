import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart';
import '../analysis/insights.dart';
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../theme/ply_theme.dart';
import '../training/remediation.dart';
import '../training/training_controller.dart';
import '../training/weakness_themes.dart';
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';
import 'services.dart';
import 'training/training_screen.dart';

/// Results, accuracy overall, by colour and by phase, in one flat block.
class OverviewSection extends StatelessWidget {
  const OverviewSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: PlyPalette.of(context).muted);
    final n = ins.reviewedGames;
    final w = ins.results['win']!,
        d = ins.results['draw']!,
        l = ins.results['loss']!;
    final played = w + d + l;
    String acc(double? v) => v == null ? '–' : '${v.toStringAsFixed(1)}%';
    String perGame(MoveClass c) => (ins.count(c) / n).toStringAsFixed(1);
    StatBlock colour(Side side) {
      final c = ins.byColour[side]!;
      return StatBlock(
        label: side.label,
        value: acc(c.accuracy),
        note:
            '${plural(c.games, 'game')} · score '
            '${c.score == null ? '–' : pct(c.score!)}',
      );
    }

    const gap = Space.lg;
    return InsightsSection(
      title: 'Overview',
      about:
          'Score counts a win as 1 and a draw as ½. Phases are estimated: '
          'opening is the first 10 moves, endgame at most 6 pieces besides '
          'kings and pawns.',
      children: [
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            StatBlock(label: 'Games', value: '$n'),
            StatBlock(
              label: 'Score',
              value: played == 0 ? '–' : pct((w + d / 2) / played),
              note: '$w won · $d drawn · $l lost',
            ),
            StatBlock(label: 'Accuracy', value: acc(ins.averageAccuracy)),
            colour(Side.white),
            colour(Side.black),
          ],
        ),
        const SizedBox(height: Space.md),
        const Hairline(),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final ph in Phase.values)
              StatBlock(
                label:
                    '${ph.name[0].toUpperCase()}${ph.name.substring(1)} accuracy',
                value: acc(ins.phaseAccuracy[ph]),
                note: '${ins.phaseMoves[ph]} moves',
              ),
            StatBlock(
              label: 'Inaccuracies per game',
              value: perGame(MoveClass.inaccuracy),
            ),
            StatBlock(
              label: 'Mistakes per game',
              value: perGame(MoveClass.mistake),
            ),
            StatBlock(
              label: 'Blunders per game',
              value: perGame(MoveClass.blunder),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        Text(
          'Moves from the opening book and forced moves are left out.',
          style: muted,
        ),
      ],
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
        ] else if (ins.trend.length >= 2)
          Text(
            'Review more than 10 games to compare recent and earlier accuracy.',
            style: muted,
          ),
      ],
    );
  }
}

/// Openings where the first moves go wrong again and again.
class OpeningsSection extends StatelessWidget {
  const OpeningsSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final muted = tabular(
      theme.textTheme.bodySmall?.copyWith(color: PlyPalette.of(context).muted),
    );
    return InsightsSection(
      title: 'Openings with repeated early errors',
      children: [
        for (final o in ins.openingProblems) ...[
          const Hairline(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    o.opening,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${plural(o.errors, 'error')} in ${plural(o.games, 'game')}',
                  style: muted,
                ),
                TextButton(
                  onPressed: () => s.openTraining(
                    TrainingPage.openings,
                    OpeningFocus(o.side, o.opening.split(':').first.trim()),
                  ),
                  child: const Text('Train opening'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Thumbnails of the tactics that were missed, with one button to drill them.
class MissedTacticsSection extends StatelessWidget {
  const MissedTacticsSection({super.key, required this.ins});
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: PlyPalette.of(context).muted);
    return InsightsSection(
      title: 'Missed tactics to review',
      trailing: TextButton(
        onPressed: ins.missedTactics.isEmpty
            ? null
            : () => InsightsActions.drillTactics(context, ins),
        child: const Text('Drill all missed tactics'),
      ),
      children: [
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
                title: 'Move ${m.game.game.positionAt(m.review.ply).fullmoves}',
                subtitle: m.game.title,
                onTap: () => s.open(m.game, atPly: m.review.ply),
              ),
          ],
        ),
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
    final games = ins.reviewedGames;
    final rows = [...ins.weaknesses]
      ..sort(
        (a, b) => b.evidence(games).index.compareTo(a.evidence(games).index),
      );
    return InsightsSection(
      title: 'Areas of your game',
      about:
          'Each area is compared with your moves outside it, counting the '
          'same kind of error. It is called recurring only when clearly '
          'higher, in at least $minGamesForPattern games.',
      children: [
        for (final w in rows) ...[const Hairline(), WeaknessTile(w, games)],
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

  /// Opens a custom puzzle collection for this area.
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
    final muted = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final color = switch (ev) {
      Evidence.recurring => classColor(MoveClass.mistake),
      _ => chartColor(context),
    };
    // Bars share one scale: twice the rate elsewhere fills the bar.
    final scale = w.baselineRate <= 0 ? 1.0 : w.baselineRate * 2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: w.description,
            child: Row(
              children: [
                Icon(_icons[w.title], size: 18, color: p.muted),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(w.title, style: theme.textTheme.bodyMedium),
                ),
                if (ev == Evidence.insufficient) ...[
                  SizedBox(
                    width: 120,
                    child: FlatBar(
                      fraction: w.sample / minSampleMoves,
                      color: color,
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Text(
                      games < minGamesForInsights
                          ? '$games / $minGamesForInsights games'
                          : '${w.sample} / $minSampleMoves moves',
                      textAlign: TextAlign.end,
                      style: muted,
                    ),
                  ),
                ] else ...[
                  SizedBox(
                    width: 120,
                    child: FlatBar(
                      fraction: w.rate / scale,
                      marker: w.baselineRate / scale,
                      color: color,
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Text(
                      '${pct(w.rate)} vs ${pct(w.baselineRate)}',
                      textAlign: TextAlign.end,
                      style: muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (ev != Evidence.insufficient)
            Padding(
              padding: const EdgeInsets.only(left: 30, top: 2),
              child: Text(
                '${ev.label} · ${w.occurrences} of ${w.sample} moves in '
                '${plural(w.games, 'game')}; your other moves '
                '${pct(w.baselineRate)}',
                style: muted,
              ),
            ),
          if (ev == Evidence.recurring && themesForWeakness(w.title).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 22),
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

/// Learning points by kind, folded away until wanted.
class LearningSection extends StatefulWidget {
  const LearningSection({super.key, required this.ins});
  final Insights ins;

  @override
  State<LearningSection> createState() => _LearningSectionState();
}

class _LearningSectionState extends State<LearningSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final ins = widget.ins;
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = tabular(theme.textTheme.bodySmall?.copyWith(color: p.muted));
    final kinds = ins.lessons.entries.toList()
      ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    return InsightsSection(
      title: 'Learning points',
      about:
          'From ${plural(ins.reviewedGames, 'reviewed game')}. Recurring only '
          'when seen in $minGamesForPattern or more games.',
      trailing: kinds.isEmpty
          ? null
          : TextButton(
              onPressed: () => setState(() => _open = !_open),
              child: Text(_open ? 'Hide' : 'Show ${kinds.length}'),
            ),
      children: [
        if (kinds.isEmpty) Text('None yet.', style: muted),
        if (_open)
          for (final e in kinds) ...[
            const Hairline(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(e.key.label)),
                  Text(
                    '${e.value.$1}× in ${plural(e.value.$2, 'game')}'
                    '${ins.isRecurring(e.key) ? ' · recurring' : ''}',
                    style: muted?.copyWith(
                      color: ins.isRecurring(e.key)
                          ? classColor(MoveClass.mistake)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}

/// Positions the player pinned, kept at the bottom.
class PinnedSection extends StatelessWidget {
  const PinnedSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: PlyPalette.of(context).muted);
    Position? fromFen(String fen) {
      try {
        return ChessGame.fromFen(fen).initial;
      } catch (_) {
        return null;
      }
    }

    return InsightsSection(
      title: 'Positions to revisit',
      children: [
        if (s.store.positions.isEmpty)
          Text(
            'Pin positions from the Analyze screen menu or from a reviewed '
            'mistake.',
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
      ],
    );
  }
}
