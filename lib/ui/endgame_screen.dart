import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../audio/sounds.dart';
import '../engine/uci.dart';
import '../training/endgames.dart';
import 'analysis_controller.dart';
import 'board/chess_board.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

/// Plays one textbook ending against Stockfish.
class EndgameScreen extends StatefulWidget {
  const EndgameScreen(this.drill, {super.key});
  final EndgameDrill drill;

  @override
  State<EndgameScreen> createState() => _EndgameScreenState();
}

class _EndgameScreenState extends State<EndgameScreen> {
  late var _game = EndgameGame(widget.drill);
  String? _error;
  AnalysisController? _analysis;
  bool _engineWasOn = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_analysis != null) return;
    final a = _analysis = Services.of(context).analysis;
    // One engine: live analysis steps aside while the drill is open.
    _engineWasOn = a.engineOn;
    if (a.engineOn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => a.toggleEngine());
    }
  }

  @override
  void dispose() {
    final a = _analysis!;
    if (_engineWasOn && !a.engineOn) {
      scheduleMicrotask(a.toggleEngine);
    }
    super.dispose();
  }

  void _play(EndgameGame game, NormalMove move) {
    final before = game.position;
    game.play(move);
    unawaited(Services.of(context).sound?.play(moveSound(before, move)));
    setState(() {});
  }

  Future<void> _playerMove(NormalMove move) async {
    final game = _game;
    _play(game, move);
    if (!game.over) await _reply(game);
  }

  Future<void> _reply(EndgameGame game) async {
    setState(() => _error = null);
    try {
      final engine = await Services.of(context).engine.engine;
      SearchResult r;
      var tries = 0;
      do {
        r = await engine.search(
          fen: widget.drill.fen,
          moves: game.moves,
          turn: game.position.turn,
          movetime: const Duration(milliseconds: 600),
        );
      } while (r.stopped && r.best == null && ++tries < 3);
      if (!mounted || !identical(game, _game)) return;
      final best = r.bestMove == null ? null : Move.parse(r.bestMove!);
      if (r.best != null) game.judge(r.best!.eval);
      if (game.over) {
        setState(() {});
      } else if (best is NormalMove) {
        _play(game, best);
      } else {
        setState(() => _error = 'Stockfish gave no move. Try again.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Stockfish is unavailable: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final drill = widget.drill;
    final game = _game;
    final busy = services.analysis.reviewing;
    final side = drill.player == Side.white ? 'White' : 'Black';
    final last = game.lastMove;
    return Scaffold(
      appBar: AppBar(title: Text(drill.title)),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 760;
          final size = max(
            240.0,
            min(
              wide ? c.maxWidth - 392 : c.maxWidth - 32,
              wide ? c.maxHeight - 32 : c.maxHeight * 0.6,
            ),
          );
          final board = SizedBox.square(
            dimension: size,
            child: ChessBoard(
              position: game.position,
              orientation: drill.player,
              showCoordinates: services.settings.showCoordinates,
              lastMove: last is NormalMove ? (last.from, last.to) : null,
              onMove: game.playersTurn && !busy ? _playerMove : null,
            ),
          );
          final panel = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${drill.goal.label} · you are $side',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(drill.tip, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              if (busy)
                Text(
                  'Stockfish is still analysing your game. Wait for it to '
                  'finish.',
                  style: muted,
                )
              else if (game.over)
                Text(
                  game.reason!,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: game.result == EndgameResult.success
                        ? classColor(MoveClass.best)
                        : theme.colorScheme.error,
                  ),
                )
              else
                Text(
                  game.playersTurn ? 'Your move.' : 'Stockfish is thinking…',
                  style: muted,
                ),
              if (_error != null) ...[
                Text(_error!, style: muted),
                TextButton(
                  onPressed: () => _reply(game),
                  child: const Text('Ask Stockfish again'),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _error = null;
                  _game = EndgameGame(drill);
                }),
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Start again'),
              ),
            ],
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
                      SizedBox(width: 320, child: panel),
                    ],
                  )
                : Column(children: [board, const SizedBox(height: 16), panel]),
          );
        },
      ),
    );
  }
}
