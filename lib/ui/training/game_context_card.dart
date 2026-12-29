import 'package:flutter/material.dart';

import '../../theme/ply_theme.dart';
import '../../training/game_context.dart';

/// Where a position comes from in the player's own game, with the ways to
/// look at it: their move as a dashed arrow, the moves before, and (once the
/// position is over) why their move failed.
class GameContextCard extends StatelessWidget {
  const GameContextCard(
    this.game, {
    super.key,
    this.over = false,
    this.showMove = false,
    this.onShowMove,
    this.peek = 0,
    this.onPeek,
    this.onWhy,
  });

  final GameContext game;

  /// Solved or given up: [onWhy] replaces the other buttons.
  final bool over;
  final bool showMove;
  final ValueChanged<bool>? onShowMove;

  /// Half-moves the board is back from the position to solve.
  final int peek;
  final ValueChanged<int>? onPeek;

  /// Null while it cannot be played.
  final VoidCallback? onWhy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final back = onPeek;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: p.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(game.title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (over)
                OutlinedButton.icon(
                  onPressed: onWhy,
                  icon: const Icon(Icons.help_outline, size: 18),
                  label: const Text('See why my game move failed'),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: onShowMove == null
                      ? null
                      : () => onShowMove!(!showMove),
                  icon: Icon(
                    showMove
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                  label: Text(
                    showMove ? 'Hide my game move' : 'Show my game move',
                  ),
                ),
                if (game.canGoBack > 0)
                  Tooltip(
                    message: 'See how the position came about',
                    child: OutlinedButton.icon(
                      onPressed: back == null || peek >= game.canGoBack
                          ? null
                          : () => back(peek + 1),
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('Step back'),
                    ),
                  ),
                if (peek > 0)
                  FilledButton.icon(
                    onPressed: back == null ? null : () => back(0),
                    icon: const Icon(Icons.last_page, size: 18),
                    label: const Text('Back to the puzzle'),
                  ),
              ],
            ],
          ),
          if (!over && peek > 0) ...[
            const SizedBox(height: 6),
            Text(
              '$peek half-move${peek == 1 ? '' : 's'} earlier',
              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ],
      ),
    );
  }
}
