import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../analysis/review.dart' show MoveClass, Thresholds;
import '../chess/chess_game.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
import '../training/game_context.dart';
import '../training/habit_drill.dart';
import '../training/refutation.dart';
import '../training/remediation.dart';
import '../training/training_controller.dart' show MoveFeedback;
import 'analysis_controller.dart';
import 'board/feedback_board.dart';
import 'analyze_screen.dart' show PuzzleAnalysisScreen;
import 'import_export.dart' show snackKnown;
import 'services.dart';
import 'shortcuts.dart';
import 'training/game_context_card.dart';

/// Opens a drill on [items] (positions from the player's own games). The
/// engine grades quiet answers when it is free; during a bulk review or when
/// it cannot start, only the engine's best move passes.
///
/// [review] is the mistake review of one analysed game: a missed position joins
/// the player's blunders.
Future<void> openHabitDrill(
  BuildContext context,
  List<HabitPosition> items, {
  bool review = false,
}) async {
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
    fetch: free ? s.refuter : null,
    cancelSearch: s.engine.stop,
    blunders: s.training.blunders,
    mistakes: review,
    thinkSeconds: s.settings.thinkSeconds,
    sound: (x, {after}) => unawaited(s.sound?.play(x, after: after)),
    onComplete: () {
      final h = items.first.habit;
      if (h != null) s.focus?.drillDone(h);
    },
  );
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (ctx) => HabitDrillScreen(
        drill,
        title: review ? 'Learn from your mistakes' : 'Habit drill',
        showCoordinates: s.settings.showCoordinates,
        demonstrate: s.settings.demonstrateWrong,
        contextOf: (p) => habitContext(p, s.store.games, s.settings.thresholds),
        onAnalyse: (item) => _analyse(ctx, s, item),
        onThinkSeconds: (n) =>
            unawaited(s.settings.update((x) => x.thinkSeconds = n)),
      ),
    ),
  );
  drill.dispose();
  s.analysis.resumeLive();
}

/// Opens [item]'s position on an analysis board of its own, over the drill,
/// so the drill is still there when the player comes back.
void _analyse(BuildContext context, Services s, HabitPosition item) {
  final board =
      AnalysisController(
          engine: s.engine,
          store: s.store,
          settings: s.settings,
          sound: s.sound,
        )
        ..rateEveryMove = true
        ..load(ChessGame.fromFen(item.fen), orientation: item.side)
        ..toggleEngine();
  Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (ctx) => s.withAnalysis(
            board,
            PuzzleAnalysisScreen(onBack: () => Navigator.of(ctx).pop()),
          ),
        ),
      )
      .whenComplete(() {
        if (board.engineOn) board.toggleEngine();
        // After this frame, when nothing listens to it any more.
        WidgetsBinding.instance.addPostFrameCallback((_) => board.dispose());
      });
}

(Square, Square)? _squares(String? uci) => uci == null || uci.length < 4
    ? null
    : (
        Square.fromName(uci.substring(0, 2)),
        Square.fromName(uci.substring(2, 4)),
      );

class HabitDrillScreen extends StatefulWidget {
  const HabitDrillScreen(
    this.drill, {
    this.showCoordinates = true,
    this.demonstrate = true,
    this.contextOf,
    this.onAnalyse,
    this.onThinkSeconds,
    this.title = 'Habit drill',
    super.key,
  });
  final HabitDrill drill;
  final String title;

  final bool showCoordinates;

  /// Play a wrong move's punishment by itself; when false a "Why?" button
  /// plays it on request.
  final bool demonstrate;

  /// Finds the game of a position; null: only what the position itself says.
  final GameContext? Function(HabitPosition item)? contextOf;

  /// Opens a position on an analysis board (hidden when null).
  final void Function(HabitPosition item)? onAnalyse;

  /// Remembers a new length for the "Think first" wait.
  final void Function(int seconds)? onThinkSeconds;

  @override
  State<HabitDrillScreen> createState() => _HabitDrillScreenState();
}

class _HabitDrillScreenState extends State<HabitDrillScreen> {
  Timer? _timer;

  /// Whole seconds waited on the locked position.
  int _waited = 0;
  int _lockedFor = -1;

  /// The demo on the board, and the one the drill offered that we have
  /// already decided about (so a new answer plays at most once).
  DemoPlayer? _player;
  Demo? _considered;

  /// A move shown as an arrow while the pointer is over its chip.
  (String, Color)? _preview;
  bool _details = false;

  /// The game of the position on the board, looked up once per position.
  GameContext? _game;
  int _gameOf = -1;
  bool _showGameMove = false;

  /// Half-moves the board is back from the position to solve.
  int _peek = 0;
  bool _lookingUp = false, _noLine = false;

  HabitDrill get d => widget.drill;

  GameContext? get game {
    if (_gameOf != d.index) {
      _gameOf = d.index;
      _peek = 0;
      _showGameMove = _noLine = false;
      _game =
          widget.contextOf?.call(d.item) ??
          habitContext(d.item, const [], const Thresholds());
    }
    return _game;
  }

  /// Plays why the game move failed, once the position is over.
  Future<void> _whyGameMove() async {
    final here = d.index;
    setState(() => _lookingUp = true);
    final demo = await d.gameMoveDemo();
    if (!mounted) return;
    setState(() {
      _lookingUp = false;
      _noLine = demo == null;
    });
    if (demo != null && d.index == here && d.state == DrillState.answered) {
      _start(demo);
    }
  }

  /// For the panel widgets, which live outside this State.
  void update(VoidCallback f) => setState(f);

  @override
  void initState() {
    super.initState();
    d.addListener(_onDrill);
  }

  @override
  void dispose() {
    d.removeListener(_onDrill);
    _timer?.cancel();
    _player?.cancel();
    super.dispose();
  }

  /// A new answer's demo plays by itself (a wrong move's punishment, a
  /// give-up's better move); the player's next try drops it.
  void _onDrill() {
    if (!mounted) return;
    final demo = d.state == DrillState.answered ? d.demo : null;
    if (identical(demo, _considered)) {
      if (d.state != DrillState.answered && _player != null) _drop();
      return;
    }
    _considered = demo;
    _drop();
    if (demo == null) return;
    final auto =
        (d.feedback == MoveFeedback.wrong && widget.demonstrate) ||
        d.feedback == MoveFeedback.solution;
    if (auto) _start(demo);
  }

  void _drop() {
    _player?.cancel();
    if (_player != null && mounted) setState(() => _player = null);
  }

  void _start(Demo demo) {
    _player?.cancel();
    final p = DemoPlayer(
      demo,
      sound: d.sound,
      instant: MediaQuery.disableAnimationsOf(context),
    )..play();
    setState(() {
      _player = p;
      _preview = null;
    });
  }

  /// A click, Esc or Space on the board while a demo is up: for a wrong move
  /// that means "let me try again".
  void _onCancel() {
    final bad = !(_player?.demo.good ?? true);
    setState(() => _player = null);
    if (bad && d.feedback == MoveFeedback.wrong) d.tryAgain();
  }

  /// Runs the "Think first" countdown once per locked position.
  void _syncLock() {
    if (d.locked && _lockedFor != d.index) {
      _lockedFor = d.index;
      _waited = 0;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() => _waited++);
        if (_waited >= d.thinkSeconds) d.unlock();
      });
    } else if (!d.locked) {
      _timer?.cancel();
    }
  }

  /// A new wait counts from when this position came up, so the time already
  /// spent thinking is kept.
  void _setThink(int seconds) {
    setState(() => d.thinkSeconds = seconds);
    if (_waited >= seconds) d.unlock();
    widget.onThinkSeconds?.call(seconds);
  }

  String _san(String? uci) {
    final m = uci == null ? null : Move.parse(uci);
    if (m == null || !d.position.isLegal(m)) return '';
    return d.position.makeSan(m).$2;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) {
        _syncLock();
        final hint = d.hintMove;
        final preview = _preview;
        final shown = _squares(d.shownUci);
        final g = game;
        final open =
            d.shown == null &&
            (d.state == DrillState.asking || d.state == DrillState.locked);
        if (!open) _peek = 0;
        final back = g != null && _peek > 0 ? g.steps[_peek] : null;
        final board = FeedbackBoard(
          position: back?.$1 ?? d.boardPosition,
          orientation: d.side,
          showCoordinates: widget.showCoordinates,
          feedback: back == null ? d.feedback : MoveFeedback.none,
          feedbackId: d.feedbackId,
          lastMove: back != null ? _squares(back.$2) : shown,
          markMove: d.feedback == MoveFeedback.none || back != null
              ? null
              : shown,
          hintFrom: back == null ? d.hintFrom : null,
          gameMove: _showGameMove && open && back == null
              ? _squares(g?.playedUci)
              : null,
          arrow: back != null
              ? null
              : preview != null
              ? _squares(preview.$1)
              : hint is NormalMove
              ? (hint.from, hint.to)
              : null,
          arrowColor: preview?.$2 ?? feedbackGreen.withValues(alpha: 0.85),
          onMove: d.state == DrillState.asking && back == null ? d.play : null,
          demo: _player,
          onDemoCancel: _onCancel,
        );
        final p = PlyPalette.of(context);
        final panel = Container(
          decoration: p.panelBox(),
          clipBehavior: Clip.antiAlias,
          child: _Panel(this),
        );
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            actions: [
              if (d.items.any((x) => x.thinkFirst))
                _ThinkMenu(seconds: d.thinkSeconds, onChanged: _setThink),
              const SizedBox(width: Space.sm),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth >= 900) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: Center(child: board)),
                        const SizedBox(width: 16),
                        SizedBox(width: 400, child: panel),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: SizedBox(
                        height: c.maxHeight * 0.55,
                        child: Center(child: board),
                      ),
                    ),
                    Expanded(child: panel),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

String _thinkLabel(int seconds) => seconds == 0 ? 'Off' : '$seconds s';

/// How long the board stays locked on rushed positions.
class _ThinkMenu extends StatelessWidget {
  const _ThinkMenu({required this.seconds, required this.onChanged});
  final int seconds;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: 'Time to think before you can move',
    initialValue: seconds,
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final n in thinkChoices)
        CheckedPopupMenuItem(
          value: n,
          checked: n == seconds,
          child: Text(_thinkLabel(n)),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, size: 18),
          const SizedBox(width: Space.xs),
          Text('Think first: ${_thinkLabel(seconds)}'),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel(this.s);
  final _HabitDrillScreenState s;

  HabitDrill get d => s.d;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final item = d.item;
    final answered = d.state == DrillState.answered;
    final white = d.side == Side.white;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (d.finished)
          ..._summary(context)
        else ...[
          Text(
            '${item.label} · Position ${d.index + 1} of ${d.items.length}',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          _DrillStrip(d),
          const SizedBox(height: 12),
          if (s.game case final game?) ...[
            GameContextCard(
              game,
              over:
                  answered && (d.passed || d.feedback == MoveFeedback.solution),
              showMove: s._showGameMove,
              onShowMove: (on) => s.update(() => s._showGameMove = on),
              peek: s._peek,
              onPeek: answered || d.checking || d.feedback == MoveFeedback.retry
                  ? null
                  : (n) => s.update(() => s._peek = n),
              onWhy: s._lookingUp ? null : s._whyGameMove,
            ),
            if (s._noLine)
              Text(
                'No line to show right now. Try again in a moment.',
                style: muted,
              ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 14,
                  color: white ? Colors.white : Colors.black,
                  shadows: const [Shadow(blurRadius: 2)],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your turn · ${white ? 'White' : 'Black'} to move',
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (d.checking) ...[
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text('Checking…', style: muted),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (d.locked)
            _think(context)
          else if (answered || d.feedback == MoveFeedback.retry)
            _FeedbackCard(s)
          else
            _prompt(context),
          const SizedBox(height: 12),
          _actions(context),
        ],
      ],
    );
  }

  List<Widget> _summary(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return [
      Text('Finished', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      _DrillStrip(d),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: p.cardBox(),
        child: Text(
          '${d.right} right first time · ${d.wrong} missed · '
          '${d.skipped} skipped'
          '${d.known == 0 ? '' : ' · ${d.known} known already'}',
          style: theme.textTheme.titleSmall,
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        autofocus: true,
        onPressed: () => Navigator.of(context).maybePop(),
        child: const Text('Close'),
      ),
    ];
  }

  Widget _think(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final total = d.thinkSeconds;
    final calm = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: p.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Think first', style: theme.textTheme.titleSmall),
              ),
              Text(
                '${total - s._waited} s',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Glides to where the bar will be at the next second.
          TweenAnimationBuilder<double>(
            key: ValueKey(d.index),
            tween: Tween(begin: 0, end: (s._waited + (calm ? 0 : 1)) / total),
            duration: calm ? Duration.zero : const Duration(seconds: 1),
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 4,
              color: p.muted,
              backgroundColor: p.line,
              borderRadius: BorderRadius.circular(controlRadius),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Find candidate moves & opponent\'s threat…'),
          Text(
            'Right-drag to draw arrows, right-click for circles.',
            style: muted,
          ),
          if (d.item.seconds != null)
            Text(
              'In the game you took ${d.item.seconds!.round()} s.',
              style: muted,
            ),
        ],
      ),
    );
  }

  Widget _prompt(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: p.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Find a better move than you played in your game',
            style: theme.textTheme.titleSmall,
          ),
          if (d.hintLevel == 1)
            Text('Hint: move the highlighted piece.', style: muted)
          else if (d.hintLevel >= 2)
            Text('Hint: the arrow shows the move.', style: muted)
          else if (d.message != null)
            Text(d.message!, style: muted),
        ],
      ),
    );
  }

  /// Back to the start of a missed position, to try again.
  void _retry() {
    s._player?.cancel();
    s.update(() => s._player = null);
    d.tryAgain();
  }

  Widget _actions(BuildContext context) {
    final answered = d.state == DrillState.answered;
    final asking = d.state == DrillState.asking || d.checking;
    // Missed and the answer still to be found.
    final missed = answered && !d.passed && d.feedback != MoveFeedback.solution;
    final analyse = s.widget.onAnalyse;
    Widget hint(VoidCallback? onPressed, String label) => Tooltip(
      message: 'First the piece, then the move. Costs first-try credit.',
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.lightbulb_outline, size: 18),
        label: Text(label),
      ),
    );
    Widget giveUp(VoidCallback onPressed) => Tooltip(
      message: 'Shows the better move; the position counts as missed',
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.flag_outlined, size: 18),
        label: const Text('Give up'),
      ),
    );
    return Hotkeys(
      bindings: () => s._player != null
          ? {
              // Ends the line, as Space and Esc do on the board.
              const KeyCombo(LogicalKeyboardKey.enter): () {
                s._player!.cancel();
                s._onCancel();
              },
            }
          : {
              ...onwardKeys(
                missed
                    ? _retry
                    : answered
                    ? d.next
                    : null,
              ),
              retryKey: asking
                  ? d.reset
                  : answered && !d.passed
                  ? _retry
                  : null,
              hintKey: asking && !d.checking && d.hintLevel < 2
                  ? d.hint
                  : missed
                  ? () {
                      _retry();
                      d.hint();
                    }
                  : null,
            },
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (asking) ...[
            hint(
              d.checking || d.hintLevel >= 2 ? null : d.hint,
              d.hintLevel == 0 ? 'Hint' : 'More (${d.hintLevel}/2)',
            ),
            Tooltip(
              message: 'Back to the starting position',
              child: OutlinedButton.icon(
                onPressed: d.reset,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Reset'),
              ),
            ),
            giveUp(d.giveUp),
            TextButton(onPressed: d.skip, child: const Text('Skip')),
          ],
          if (missed) ...[
            FilledButton.icon(
              autofocus: true,
              onPressed: _retry,
              icon: const Icon(Icons.replay, size: 18),
              label: const Text('Try again'),
            ),
            hint(() {
              _retry();
              d.hint();
            }, 'Hint'),
            giveUp(() {
              _retry();
              d.giveUp();
            }),
            TextButton(onPressed: d.skip, child: const Text('Skip')),
          ],
          if (d.canRetire && !d.checking)
            Tooltip(
              message:
                  'Never ask this position again, here or in Your blunders',
              child: TextButton(
                onPressed: () {
                  s._player?.cancel();
                  s.update(() => s._player = null);
                  snackKnown(context, d.know());
                },
                child: const Text('I know this'),
              ),
            ),
          if (answered && !missed) ...[
            if (!d.passed)
              OutlinedButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Try again'),
              ),
            if (analyse != null)
              OutlinedButton.icon(
                onPressed: () => analyse(d.item),
                icon: const Icon(Icons.manage_search, size: 18),
                label: const Text('Analyse position'),
              ),
            FilledButton.icon(
              autofocus: true,
              onPressed: d.next,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(d.isLast ? 'Finish' : 'Next'),
            ),
          ],
        ],
      ),
    );
  }
}

/// One square per position, the same design as the puzzle result strip.
class _DrillStrip extends StatelessWidget {
  const _DrillStrip(this.d);
  final HabitDrill d;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [for (var i = 0; i < d.items.length; i++) _square(context, i)],
  );

  Widget _square(BuildContext context, int i) {
    final current = i == d.index && !d.finished;
    final (outcome, word) = switch (d.outcomes[i]) {
      DrillMark.right => (
        (PlyPalette.of(context).green, Icons.check),
        'right first time',
      ),
      DrillMark.helped => (
        (PlyPalette.of(context).yellow, Icons.check),
        'solved with help',
      ),
      DrillMark.missed => ((PlyPalette.of(context).red, Icons.close), 'missed'),
      DrillMark.skipped => (
        (classColor(context, MoveClass.forced), Icons.skip_next),
        'skipped',
      ),
      DrillMark.known => (
        (classColor(context, MoveClass.forced), Icons.done_all),
        'known already',
      ),
      DrillMark.todo => (null, current ? 'now' : 'to come'),
    };
    return ResultSquare(
      tooltip: 'Position ${i + 1}: $word',
      outcome: outcome,
      current: current,
    );
  }
}

/// The answer in plain words: a verdict, one sentence why, the ways to see it
/// on the board, and the technical line (moves and numbers) tucked below.
class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard(this.s);
  final _HabitDrillScreenState s;

  HabitDrill get d => s.d;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final retry = d.feedback == MoveFeedback.retry;
    final color = d.passed
        ? feedbackGreen
        : retry
        ? feedbackAmber
        : d.feedback == MoveFeedback.solution
        ? feedbackGreen
        : feedbackRed;
    final icon = d.passed
        ? Icons.check_circle
        : retry
        ? Icons.info
        : d.feedback == MoveFeedback.solution
        ? Icons.lightbulb
        : Icons.cancel;
    // The engine's move stays secret after a miss until the player solves the
    // position or gives up.
    final revealed = d.passed || d.feedback == MoveFeedback.solution;
    final demo = d.demo;
    final playing = s._player != null;
    final mine = d.shownUci;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Container(
        key: ValueKey('${d.index} ${d.feedbackId}'),
        padding: const EdgeInsets.all(12),
        decoration: p.cardBox(accent: color),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    d.headline ?? '',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            if (d.reason != null) ...[
              const SizedBox(height: 6),
              Text(d.reason!, style: theme.textTheme.bodyMedium),
            ],
            if (!retry && demo != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!demo.good)
                    OutlinedButton.icon(
                      onPressed: () => s._start(demo),
                      icon: Icon(
                        playing ? Icons.replay : Icons.play_arrow,
                        size: 18,
                      ),
                      label: Text(
                        s.widget.demonstrate ? 'Replay refutation' : 'Why?',
                      ),
                    ),
                  if (demo.good && d.passed)
                    OutlinedButton.icon(
                      onPressed: () => s._start(demo),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('See follow-up'),
                    ),
                  if (d.feedback == MoveFeedback.solution)
                    OutlinedButton.icon(
                      onPressed: () => s._start(demo),
                      icon: const Icon(Icons.replay, size: 18),
                      label: const Text('Replay'),
                    ),
                ],
              ),
            ],
            if (mine != null || revealed) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (mine != null && s._san(mine).isNotEmpty)
                    _MoveChip(
                      'Your move ${s._san(mine)}',
                      color: d.passed ? p.green : p.red,
                      onPreview: (on) => s.update(
                        () => s._preview = on
                            ? (mine, d.passed ? feedbackGreen : feedbackRed)
                            : null,
                      ),
                    ),
                  if (revealed && (!d.passed || d.item.bestUci != mine))
                    _MoveChip(
                      'Best ${d.item.bestSan}',
                      color: p.green,
                      onPreview: (on) => s.update(
                        () => s._preview = on
                            ? (d.item.bestUci, feedbackGreen)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
            if (revealed && d.message != null) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => s.update(() => s._details = !s._details),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s._details ? 'Hide details' : 'Details',
                        style: muted,
                      ),
                      Icon(
                        s._details ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: p.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (s._details) Text(d.message!, style: muted),
            ],
          ],
        ),
      ),
    );
  }
}

/// A move as a small chip; hovering (or tapping) shows it on the board.
class _MoveChip extends StatelessWidget {
  const _MoveChip(this.label, {required this.color, required this.onPreview});
  final String label;
  final Color color;
  final void Function(bool on) onPreview;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onPreview(true),
      onExit: (_) => onPreview(false),
      child: GestureDetector(
        onTap: () => onPreview(true),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            border: Border.all(color: color.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label, style: Theme.of(context).textTheme.labelMedium),
        ),
      ),
    );
  }
}
