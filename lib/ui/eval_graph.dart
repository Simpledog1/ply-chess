import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';

const accuracyNote =
    'Accuracy follows the Lichess formula: each move scores 0–100 from how much '
    'it lowered your winning chances, as estimated by Stockfish at a fixed depth. '
    'Ply reports the plain average over your moves. It is an estimate: it depends on '
    'search depth, treats every move equally (easy recaptures count as much as hard '
    'decisions), and is not comparable with other sites\' numbers. Best moves and forced '
    'moves score 100.';

/// White's winning chances after every ply. Click or drag to move the board;
/// hover for the move and how the evaluation changed.
class EvalGraph extends StatelessWidget {
  const EvalGraph({
    super.key,
    required this.review,
    required this.moves,
    required this.current,
    required this.onTap,
    this.onScrub,
  });
  final GameReview review;
  final List<MoveReview?> moves;
  final int current;
  final void Function(int ply) onTap;

  /// Every position reached while dragging.
  final void Function(int ply)? onScrub;

  /// `19... Qxd4??`; counted from the standard start.
  // shortcut: a game that starts from a FEN gets move numbers from move 1.
  String _title(int position) {
    final m = position == 0 ? null : moves[position - 1];
    if (m == null) return position == 0 ? 'Start' : 'Position $position';
    final number = m.ply ~/ 2 + 1;
    return '$number${m.ply.isEven ? '.' : '...'} ${m.san}${classSymbol(m.cls)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    var last = 50.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: p.line),
      ),
      child: PlySparklineChart(
        semanticLabel: 'White\'s winning chances over the game',
        // A position not analysed yet keeps the value before it.
        values: [
          for (final e in review.positions)
            (last = e?.eval.whiteWinPercent ?? last) / 100,
        ],
        grid: const [0.25, 0.75],
        baseline: 0.5,
        markers: [
          for (final m in moves)
            if (m != null &&
                m.cls.isError &&
                review.positions[m.ply + 1] != null)
              (m.ply + 1, classColor(context, m.cls)),
        ],
        current: current,
        onSelect: onTap,
        onScrub: onScrub,
        tooltip: (i) {
          final m = i == 0 ? null : moves[i - 1];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (m != null && m.cls.isError) ...[
                    LegendDot(classColor(context, m.cls)),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      _title(i),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
              Text(
                m == null
                    ? (review.positions[i]?.eval.label ?? '')
                    : '${m.before.label} › ${m.after.label}',
                style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          );
        },
      ),
    );
  }
}
