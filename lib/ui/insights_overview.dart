import 'package:dartchess/dartchess.dart' show Position, Square;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart';
import '../analysis/insights.dart';
import '../chess/chess_game.dart';
import '../storage/game_store.dart' show SavedPosition;
import '../theme/ply_theme.dart';
import '../training/remediation.dart';
import '../training/training_controller.dart';
import 'insights_actions.dart';
import 'insights_charts.dart';
import 'insights_parts.dart';
import 'services.dart';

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
            child: Builder(
              builder: (context) {
                final errors = Text(
                  '${plural(o.errors, 'error')} in ${plural(o.games, 'game')}',
                  style: muted,
                );
                final train = TextButton(
                  onPressed: () => s.openTraining(
                    TrainingPage.openings,
                    OpeningFocus(o.side, o.opening.split(':').first.trim()),
                  ),
                  child: const Text('Train opening'),
                );
                if (crowded(context)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(o.opening), errors, train],
                  );
                }
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        o.opening,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    errors,
                    train,
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Thumbnails of the tactics that were missed, with one button to drill them:
/// the latest few, and the rest on request.
class MissedTacticsSection extends StatefulWidget {
  const MissedTacticsSection({super.key, required this.ins});
  final Insights ins;

  @override
  State<MissedTacticsSection> createState() => _MissedTacticsSectionState();
}

class _MissedTacticsSectionState extends State<MissedTacticsSection> {
  /// One row on a wide window.
  static const _few = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final ins = widget.ins;
    final missed = ins.missedTactics;
    final s = Services.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: PlyPalette.of(context).muted);
    return InsightsSection(
      title: 'Missed tactics to review',
      action: TextButton(
        onPressed: ins.missedTactics.isEmpty
            ? null
            : () => InsightsActions.drillTactics(context, missed),
        child: const Text('Drill all missed tactics'),
      ),
      children: [
        if (ins.missedTactics.isEmpty)
          Text('None found in your reviewed games.', style: muted),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final m in _all ? missed : missed.take(_few))
              PositionCard(
                position: m.game.game.positionAt(m.review.ply),
                lastMove: m.game.game.lastMoveAt(m.review.ply),
                onPractice: () => InsightsActions.drillTactics(context, [m]),
                badge: ClassBadge(m.review.cls, size: 18),
                title: 'Move ${m.game.game.positionAt(m.review.ply).fullmoves}',
                subtitle: m.game.title,
                onTap: () => s.open(m.game, atPly: m.review.ply),
              ),
          ],
        ),
        if (missed.length > _few)
          OutlinedButton.icon(
            onPressed: () => setState(() => _all = !_all),
            icon: Icon(_all ? Icons.expand_less : Icons.expand_more, size: 18),
            label: Text(_all ? 'Show fewer' : 'View all (${missed.length})'),
          ),
      ],
    );
  }
}

/// The move before a pinned position, while its game is still saved as it was.
(Square, Square)? _lastMove(Services s, SavedPosition pos) {
  final g = pos.gameId == null ? null : s.store.byId(pos.gameId!)?.game;
  final ply = pos.ply;
  return g != null &&
          ply != null &&
          ply <= g.length &&
          g.positionAt(ply).fen == pos.fen
      ? g.lastMoveAt(ply)
      : null;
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
            'Pin positions from the analysis board menu or from a reviewed '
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
                lastMove: _lastMove(s, pos),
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
