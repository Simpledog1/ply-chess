import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../audio/sounds.dart';
import '../chess/chess_game.dart';
import '../engine/uci.dart';
import '../theme/ply_theme.dart';
import '../training/endgame_catalog.dart';
import '../training/endgames.dart';
import '../training/training_controller.dart';
import 'board/chess_board.dart';
import 'endgame_picker.dart';
import 'services.dart';
import 'shortcuts.dart';

/// The endgame drills: the board beside a panel that lists the curriculum,
/// so picking a drill loads it at once. The player's side plays against
/// Stockfish at full strength.
class EndgameScreen extends StatefulWidget {
  const EndgameScreen({super.key, this.initial});

  /// The id of the drill to open; by default the first one not solved yet.
  final String? initial;

  @override
  State<EndgameScreen> createState() => _EndgameScreenState();
}

class _EndgameScreenState extends State<EndgameScreen> {
  Services? _services;
  late EndgameDrill _drill;
  late EndgameGame _game;
  int _category = 0;
  int _subcategory = 0;

  /// The side being practised when it is not the drill's own.
  Side? _side;
  String? _error;
  String? _hintText;
  BoardArrow? _hint;
  bool _thinking = false;
  bool _recorded = false;

  Listenable? _visibility;
  bool _held = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_services != null) return;
    final s = _services = Services.of(context);
    _drill = endgameDrills.firstWhere(
      (d) => d.id == widget.initial,
      orElse: () => endgameDrills.firstWhere(
        (d) => !s.endgames.solved(d.id),
        orElse: () => endgameDrills.first,
      ),
    );
    _game = EndgameGame(_drill);
    _locate(_drill);
    // One engine: live analysis steps aside while the drills are in view.
    _visibility = Listenable.merge([s.tab, s.training.page])
      ..addListener(_syncEngine);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEngine());
  }

  bool get _visible {
    final s = _services!;
    return s.tab.value == trainingTab &&
        s.training.page.value == TrainingPage.endgames;
  }

  void _syncEngine() {
    final a = _services!.analysis;
    if (_visible) {
      if (!_held && a.engineOn) {
        _held = true;
        a.toggleEngine();
      }
    } else if (_held) {
      _held = false;
      if (!a.engineOn) a.toggleEngine();
    }
  }

  @override
  void dispose() {
    _visibility?.removeListener(_syncEngine);
    final a = _services?.analysis;
    if (a != null && _held && !a.engineOn) scheduleMicrotask(a.toggleEngine);
    super.dispose();
  }

  void _locate(EndgameDrill d) {
    for (final (i, c) in endgameCategories.indexed) {
      for (final (j, s) in c.subcategories.indexed) {
        if (s.drills.any((x) => x.id == d.id)) {
          _category = i;
          _subcategory = j;
        }
      }
    }
  }

  /// Starts [d] afresh, as [side] when practising the other side.
  void _start(EndgameDrill d, {Side? side}) {
    final game = EndgameGame(d, player: side);
    setState(() {
      _drill = d;
      _side = side;
      _game = game;
      _error = null;
      _hint = null;
      _hintText = null;
      _recorded = false;
      _thinking = false;
      _locate(d);
    });
    // Switched sides: the engine has the first move.
    if (game.position.turn != game.player) unawaited(_reply(game));
  }

  void _play(NormalMove move) {
    final before = _game.position;
    _game.play(move);
    unawaited(_services!.sound?.play(moveSound(before, move)));
    _hint = null;
    _hintText = null;
  }

  /// Saves a clean or assisted solve, once.
  void _settle() {
    final g = _game;
    if (g.result != EndgameResult.success || g.practice || _recorded) return;
    _recorded = true;
    unawaited(_services!.endgames.record(_drill.id, clean: g.clean));
  }

  Future<void> _playerMove(NormalMove move) async {
    final game = _game;
    setState(() => _play(move));
    _settle();
    if (!game.over) await _reply(game);
  }

  Future<SearchResult> _search(EndgameGame game, Duration time) async {
    final engine = await _services!.engine.engine;
    final rev = game.revision;
    SearchResult r;
    var tries = 0;
    do {
      r = await engine.search(
        fen: game.drill.fen,
        moves: game.moves,
        turn: game.position.turn,
        movetime: time,
      );
    } while (r.stopped &&
        r.best == null &&
        game.revision == rev &&
        ++tries < 3);
    return r;
  }

  bool _current(EndgameGame game, int rev) =>
      mounted && identical(game, _game) && game.revision == rev;

  Future<void> _reply(EndgameGame game) async {
    final rev = game.revision;
    setState(() {
      _error = null;
      _thinking = true;
    });
    try {
      final r = await _search(game, const Duration(milliseconds: 600));
      if (!_current(game, rev)) return;
      final best = r.bestMove == null ? null : Move.parse(r.bestMove!);
      if (r.best != null) {
        final running = !game.over;
        game.judge(r.best!.eval);
        // The engine just saw that the player's move threw the result away.
        if (running && game.over) {
          unawaited(_services!.sound?.play(Sfx.wrong));
        }
      }
      setState(() {
        if (game.over) return;
        if (best is NormalMove) {
          _play(best);
        } else {
          _error = 'Stockfish gave no move. Try again.';
        }
      });
      _settle();
    } catch (e) {
      if (_current(game, rev)) {
        setState(() => _error = 'Stockfish is unavailable: $e');
      }
    } finally {
      if (_current(game, rev)) setState(() => _thinking = false);
    }
  }

  Future<void> _showHint() async {
    final game = _game;
    if (!game.playersTurn || _thinking) return;
    final rev = game.revision;
    setState(() {
      _error = null;
      _thinking = true;
    });
    try {
      final r = await _search(game, const Duration(milliseconds: 500));
      if (!_current(game, rev)) return;
      final move = r.bestMove == null ? null : Move.parse(r.bestMove!);
      if (move is NormalMove) {
        game.hints++;
        setState(() {
          _hint = BoardArrow(move.from, move.to);
          _hintText = 'Stockfish suggests ${game.position.makeSan(move).$2}.';
        });
      } else {
        setState(() => _error = 'Stockfish gave no move. Try again.');
      }
    } catch (e) {
      if (_current(game, rev)) {
        setState(() => _error = 'Stockfish is unavailable: $e');
      }
    } finally {
      if (_current(game, rev)) setState(() => _thinking = false);
    }
  }

  void _takeBack() {
    if (!_game.takeBack()) return;
    setState(() {
      _error = null;
      _hint = null;
      _hintText = null;
      _thinking = false;
      _recorded = false;
    });
  }

  void _analyse() {
    final s = _services!;
    s.analysis.load(
      ChessGame.fromFen(_game.position.fen),
      orientation: _game.player,
    );
    s.showAnalysis();
  }

  void _next() {
    final i = endgameDrills.indexWhere((d) => d.id == _drill.id);
    if (i >= 0 && i + 1 < endgameDrills.length) {
      _start(endgameDrills[i + 1]);
    }
  }

  bool get _hasNext =>
      endgameDrills.indexWhere((d) => d.id == _drill.id) <
      endgameDrills.length - 1;

  @override
  Widget build(BuildContext context) {
    final s = _services!;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([s.endgames, s.analysis]),
          builder: (context, _) => LayoutBuilder(builder: _layout),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints c) {
    final s = _services!;
    final wide = c.maxWidth >= 900;
    const gap = 16.0;
    // The board takes the height; the panel gets the width that is left.
    final side = max(
      240.0,
      wide
          ? min(c.maxHeight - gap * 2, c.maxWidth - 400 - gap * 3)
          : min(c.maxWidth - gap * 2, c.maxHeight * 0.6),
    );
    final panelWidth = min(480.0, c.maxWidth - side - gap * 3);
    final last = _game.lastMove;
    final board = SizedBox.square(
      dimension: side,
      child: ChessBoard(
        position: _game.position,
        orientation: _game.player,
        showCoordinates: s.settings.showCoordinates,
        lastMove: last is NormalMove ? (last.from, last.to) : null,
        arrows: [?_hint],
        onMove: _game.playersTurn && !s.analysis.reviewing ? _playerMove : null,
      ),
    );
    final picker = EndgamePicker(
      progress: s.endgames,
      category: _category,
      subcategory: _subcategory,
      drill: _drill,
      onCategory: (i) => setState(() {
        _category = i;
        _subcategory = 0;
      }),
      onSubcategory: (i) => setState(() => _subcategory = i),
      onDrill: _start,
    );
    if (!wide) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(gap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: board),
            const SizedBox(height: gap),
            _info(context),
            const Divider(height: 24),
            picker,
          ],
        ),
      );
    }
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          board,
          const SizedBox(width: gap * 1.5),
          SizedBox(
            width: panelWidth,
            height: side,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _info(context),
                const Divider(height: 24),
                Expanded(child: SingleChildScrollView(child: picker)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _progressLine {
    final g = _game, d = _drill;
    if (g.practice) return 'Practice · not counted';
    if (d.goal == EndgameGoal.draw) {
      return 'Held ${min(g.playerMoves, d.holdMoves)} / ${d.holdMoves} moves';
    }
    return 'Moves ${g.playerMoves}${d.par == null ? '' : ' · par ${d.par}'}';
  }

  Widget _info(BuildContext context) {
    final s = _services!;
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final figures = muted?.copyWith(fontFeatures: tabularFigures);
    final g = _game, d = _drill;
    final all = s.endgames.tally(endgameDrills).solved;
    final who = g.player == Side.white ? 'White' : 'Black';
    final busy = s.analysis.reviewing;
    final Widget status;
    if (busy) {
      status = Text(
        'Stockfish is still analysing your game. Wait for it to finish.',
        style: muted,
      );
    } else if (g.over) {
      status = Text(
        g.reason!,
        style: theme.textTheme.titleSmall?.copyWith(
          color: g.result == EndgameResult.success
              ? classColor(context, MoveClass.best)
              : theme.colorScheme.error,
        ),
      );
    } else {
      status = Text(
        g.playersTurn
            ? (_hintText ?? 'Your move.')
            : (_thinking ? 'Stockfish is thinking…' : ''),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: _hintText != null && g.playersTurn ? null : p.muted,
        ),
      );
    }
    final solved = g.over && g.result == EndgameResult.success && !g.practice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Endgame drills',
                style: theme.textTheme.titleSmall?.copyWith(color: p.muted),
              ),
            ),
            Text('$all / ${endgameDrills.length}', style: figures),
          ],
        ),
        const SizedBox(height: Space.md),
        Text(
          d.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text('${d.objective} · you are $who', style: muted),
        const SizedBox(height: Space.sm),
        Text(d.hint, style: theme.textTheme.bodyMedium),
        const SizedBox(height: Space.md),
        status,
        if (solved)
          Text(g.clean ? 'Solved cleanly.' : 'Solved with help.', style: muted),
        if (_error != null) ...[
          Text(_error!, style: muted),
          TextButton(
            onPressed: () => _reply(g),
            child: const Text('Ask Stockfish again'),
          ),
        ],
        const SizedBox(height: Space.xs),
        Text(_progressLine, style: figures),
        const SizedBox(height: Space.sm),
        Hotkeys(
          bindings: () => {
            ...onwardKeys(solved && _hasNext ? _next : null),
            retryKey: () => _start(d, side: _side),
            hintKey: g.playersTurn && !_thinking && !busy ? _showHint : null,
          },
          child: Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              _Action(
                icon: Icons.restart_alt,
                label: 'Reset',
                onTap: () => _start(d, side: _side),
              ),
              _Action(
                icon: Icons.lightbulb_outline,
                label: 'Hint',
                onTap: g.playersTurn && !_thinking && !busy ? _showHint : null,
              ),
              _Action(
                icon: Icons.undo,
                label: 'Take back',
                onTap: g.canTakeBack ? _takeBack : null,
              ),
              _Action(
                icon: Icons.swap_vert,
                label: 'Switch sides',
                onTap: () => _start(d, side: g.player.opposite),
              ),
              _Action(
                icon: Icons.manage_search,
                label: 'Analyse',
                onTap: _analyse,
              ),
              if (solved && _hasNext)
                _Action(
                  icon: Icons.arrow_forward,
                  label: 'Next drill',
                  onTap: _next,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 16),
    label: Text(label),
    style: TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
    ),
  );
}
