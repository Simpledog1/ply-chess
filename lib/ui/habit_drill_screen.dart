import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../theme/ply_theme.dart';
import '../training/habit_drill.dart';
import '../training/remediation.dart';
import 'board/chess_board.dart';
import 'services.dart';

/// Opens a drill on [items] (positions from the player's own games). The
/// engine grades quiet answers when it is free; during a bulk review or when
/// it cannot start, only the engine's best move passes.
Future<void> openHabitDrill(
  BuildContext context,
  List<HabitPosition> items,
) async {
  if (items.isEmpty) return;
  final s = Services.of(context);
  final navigator = Navigator.of(context);
  final free = !(s.bulk?.running ?? false);
  s.analysis.pauseLive();
  final drill = HabitDrill(
    items,
    evaluate: free
        ? (fen, mover) async {
            try {
              final e = await s.engine.engine;
              return await engineEvaluator(e, depth: s.settings.reviewDepth)(
                fen,
                mover,
              );
            } on Object {
              return null;
            }
          }
        : null,
    cancelSearch: s.engine.stop,
    blunders: s.training.blunders,
    onComplete: () {
      final h = items.first.habit;
      if (h != null) s.focus?.drillDone(h);
    },
  );
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) =>
          HabitDrillScreen(drill, showCoordinates: s.settings.showCoordinates),
    ),
  );
  drill.dispose();
  s.analysis.resumeLive();
}

class HabitDrillScreen extends StatefulWidget {
  const HabitDrillScreen(this.drill, {this.showCoordinates = true, super.key});
  final HabitDrill drill;
  final bool showCoordinates;

  @override
  State<HabitDrillScreen> createState() => _HabitDrillScreenState();
}

class _HabitDrillScreenState extends State<HabitDrillScreen> {
  Timer? _timer;
  int _left = thinkSeconds;
  int _lockedFor = -1;

  HabitDrill get d => widget.drill;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Runs the "Think first" countdown once per locked position.
  void _syncLock() {
    if (d.locked && _lockedFor != d.index) {
      _lockedFor = d.index;
      _left = thinkSeconds;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() => _left--);
        if (_left <= 0) {
          t.cancel();
          d.unlock();
        }
      });
    } else if (!d.locked) {
      _timer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) {
        _syncLock();
        final item = d.item;
        final answered = d.state == DrillState.answered;
        final panel = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(item.label, style: theme.textTheme.titleMedium),
            Text(
              d.finished
                  ? 'Finished'
                  : 'Position ${d.index + 1} of ${d.items.length} · '
                        '${d.side == Side.white ? 'White' : 'Black'} to move',
              style: muted,
            ),
            const SizedBox(height: Space.md),
            if (d.finished)
              Text(
                '${d.right} right first time · ${d.wrong} missed · '
                '${d.skipped} skipped',
                style: theme.textTheme.titleSmall,
              )
            else if (d.locked) ...[
              Text('Think first', style: theme.textTheme.titleSmall),
              const Text(
                'Check the opponent\'s threats and your candidate moves.',
              ),
              if (item.seconds != null)
                Text(
                  'In the game you took ${item.seconds!.round()} s.',
                  style: muted,
                ),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Text(
                    '$_left s',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: d.unlock,
                    child: const Text('Skip wait'),
                  ),
                ],
              ),
            ] else if (d.checking)
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: Space.sm),
                  Text('Checking…', style: muted),
                ],
              )
            else if (d.message != null)
              Text(
                d.message!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: answered && !d.passed ? theme.colorScheme.error : null,
                ),
              )
            else
              Text('Find a good move.', style: muted),
            const SizedBox(height: Space.md),
            if (d.finished)
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Close'),
              )
            else
              Row(
                children: [
                  if (answered)
                    FilledButton(
                      onPressed: d.next,
                      child: Text(d.isLast ? 'Finish' : 'Next position'),
                    ),
                  if (!answered) ...[
                    OutlinedButton(
                      onPressed: d.reset,
                      child: const Text('Reset'),
                    ),
                    const SizedBox(width: Space.sm),
                    TextButton(onPressed: d.skip, child: const Text('Skip')),
                  ],
                ],
              ),
          ],
        );
        final last = d.state == DrillState.answered
            ? Move.parse(item.bestUci)
            : null;
        return Scaffold(
          appBar: AppBar(title: const Text('Habit drill')),
          body: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 760;
              final size = max(
                240.0,
                min(
                  wide ? c.maxWidth - 412 : c.maxWidth - 32,
                  wide ? c.maxHeight - 32 : c.maxHeight * 0.55,
                ),
              );
              final board = SizedBox.square(
                dimension: size,
                child: ChessBoard(
                  position: d.position,
                  orientation: d.side,
                  showCoordinates: widget.showCoordinates,
                  lastMove: last is NormalMove ? (last.from, last.to) : null,
                  onMove: d.state == DrillState.asking ? d.play : null,
                ),
              );
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          board,
                          const SizedBox(width: 24),
                          SizedBox(width: 340, child: panel),
                        ],
                      )
                    : Column(
                        children: [board, const SizedBox(height: 16), panel],
                      ),
              );
            },
          ),
        );
      },
    );
  }
}
