/// One opening mistake: the line that leads to it plays by itself, then the
/// player finds a better move, until it is learned.
library;

import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../analysis/openings.dart';
import '../audio/sounds.dart';
import '../chess/move_speed.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
import '../training/game_context.dart' show repeatedGameMove;
import '../training/habit_drill.dart' show MoveEvaluator, engineEvaluator;
import '../training/opening_drill.dart';
import '../training/opening_judge.dart';
import '../training/refutation.dart';
import '../training/training_controller.dart' show MoveFeedback;
import 'board/feedback_board.dart';
import 'services.dart';
import 'shortcuts.dart';

/// Judges opening moves with the shared engine, at the depth of the reviews.
/// Answers null while a review owns the engine; live analysis waits meanwhile.
MoveEvaluator openingEvaluator(Services s) => (fen, mover) async {
  if ((s.bulk?.running ?? false) || s.analysis.reviewing) return null;
  final wasOn = s.analysis.engineOn;
  s.analysis.pauseLive();
  try {
    final engine = await s.engine.engine;
    return await engineEvaluator(engine, depth: s.settings.reviewDepth)(
      fen,
      mover,
    );
  } on Object {
    return null;
  } finally {
    if (wasOn) s.analysis.resumeLive();
  }
};

/// Opens the drill for [mistake]. Progress is saved in the settings.
Future<void> openOpeningFix(
  BuildContext context,
  OpeningMistake mistake,
  OpeningBook book,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) {
      final s = Services.of(context);
      return OpeningFixScreen(
        mistake: mistake,
        book: book,
        evaluate: openingEvaluator(s),
        runs: s.settings.openingRuns[mistake.key] ?? 0,
        onRuns: (n) => unawaited(
          s.settings.update((st) => st.openingRuns[mistake.key] = n),
        ),
        showCoordinates: s.settings.showCoordinates,
        sound: (x) => unawaited(s.sound?.play(x)),
      );
    },
  ),
);

(Square, Square)? _squares(Move? m) => m is NormalMove ? (m.from, m.to) : null;

class OpeningFixScreen extends StatefulWidget {
  const OpeningFixScreen({
    super.key,
    required this.mistake,
    required this.book,
    required this.evaluate,
    required this.onRuns,
    this.runs = 0,
    this.showCoordinates = true,
    this.sound,
    this.stepDelay = const Duration(milliseconds: 350),
  });

  final OpeningMistake mistake;
  final OpeningBook book;
  final MoveEvaluator evaluate;

  /// Clean runs saved before, and where a new one is reported.
  final int runs;
  final void Function(int runs) onRuns;
  final bool showCoordinates;
  final void Function(Sfx)? sound;

  /// The pace of the moves that play by themselves.
  final Duration stepDelay;

  @override
  State<OpeningFixScreen> createState() => _OpeningFixScreenState();
}

class _OpeningFixScreenState extends State<OpeningFixScreen> {
  late final _fix = OpeningFix(
    widget.mistake,
    book: widget.book,
    evaluate: widget.evaluate,
  );
  late int _runs = widget.runs;
  Timer? _timer;
  int _tries = 0;
  DemoPlayer? _player;

  OpeningMistake get mistake => widget.mistake;
  Side get side => mistake.side;

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player?.cancel();
    super.dispose();
  }

  /// Plays the line up to the mistake, a move at a time.
  void _next() {
    _timer?.cancel();
    if (_fix.ready) return;
    _timer = Timer(paced(widget.stepDelay), () {
      if (!mounted) return;
      final before = _fix.position;
      setState(_fix.step);
      widget.sound?.call(moveSound(before, _fix.lastMove!));
      _next();
    });
  }

  void _restart() {
    _player?.cancel();
    setState(() {
      _player = null;
      _fix.restart();
    });
    _next();
  }

  Future<void> _move(NormalMove m) async {
    final before = _fix.position;
    final going = _fix.play(m);
    setState(() {});
    final verdict = await going;
    if (!mounted || verdict == null) return;
    setState(() => _tries++);
    if (verdict.passes) {
      widget.sound?.call(moveSound(before, m));
    } else if (verdict == OpeningVerdict.mistake) {
      widget.sound?.call(Sfx.wrong);
    }
    if (_fix.done && _fix.clean) {
      setState(() => _runs++);
      widget.onRuns(_runs);
    }
  }

  /// How a move is punished; null when there is no line to show.
  void _why(Move move, List<String> pv) {
    final demo = refutationFrom(mistake.before, move, pv);
    if (demo == null) return;
    _player?.cancel();
    final p = DemoPlayer(
      demo,
      sound: widget.sound,
      instant: MediaQuery.disableAnimationsOf(context),
    )..play();
    setState(() => _player = p);
  }

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final verdict = _fix.answer?.verdict;
    final wrong = verdict == OpeningVerdict.mistake;
    final board = FeedbackBoard(
      position: _fix.position,
      orientation: side,
      showCoordinates: widget.showCoordinates,
      lastMove: _squares(_fix.lastMove),
      feedback: wrong
          ? MoveFeedback.wrong
          : verdict == OpeningVerdict.playable
          ? MoveFeedback.retry
          : verdict?.passes ?? false
          ? MoveFeedback.solved
          : MoveFeedback.none,
      feedbackId: _tries,
      markMove: verdict == OpeningVerdict.unknown ? null : _squares(_fix.tried),
      onMove: _fix.ready && !_fix.done && !_fix.checking ? _move : null,
      demo: _player,
      onDemoCancel: () => setState(() => _player = null),
    );
    final panel = Container(
      decoration: p.panelBox(),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: _panel(context),
      ),
    );
    return Hotkeys(
      bindings: () => _player != null
          ? {
              // Ends the line, as Space and Esc do on the board.
              const KeyCombo(LogicalKeyboardKey.enter): () {
                _player!.cancel();
                setState(() => _player = null);
              },
            }
          : {...onwardKeys(_fix.done ? _restart : null), retryKey: _restart},
      child: Scaffold(
        appBar: AppBar(title: const Text('Fix this opening mistake')),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth >= 900
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: Center(child: board)),
                        const SizedBox(width: 16),
                        SizedBox(width: 400, child: panel),
                      ],
                    ),
                  )
                : Column(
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
                  ),
          ),
        ),
      ),
    );
  }

  /// The verdict on the last try, and what to do next. The engine's move is
  /// named only once the player found a good one or gave up.
  String get _status {
    if (!_fix.ready) return 'Playing the opening…';
    if (_fix.checking) return 'Checking your move…';
    if (_fix.gaveUp) return 'The best move was ${_fix.bestSan}.';
    final a = _fix.answer;
    return switch (a?.verdict) {
      null => 'Your move. Find something better than ${mistake.san}.',
      OpeningVerdict.mistake when _fix.again => repeatedGameMove,
      OpeningVerdict.mistake =>
        '${a!.san} loses ${a.loss.round()} points of winning chances. '
            'Try another move.',
      OpeningVerdict.playable =>
        '${a!.san} is playable, but there is something better. Try again.',
      OpeningVerdict.unknown =>
        'The engine is busy, so ${a!.san} cannot be judged now. Try again '
            'in a moment.',
      _ => a!.passText,
    };
  }

  List<Widget> _panel(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final a = _fix.answer;
    final dots = side == Side.white ? '.' : '…';
    final moves = [
      for (var i = 0; i < _fix.line.length; i++)
        '${i.isEven ? '${i ~/ 2 + 1}. ' : ''}${_fix.line[i]}',
    ].join(' ');
    final verdict = a?.verdict;
    final accent = _fix.gaveUp || (verdict?.passes ?? false)
        ? p.green
        : verdict == OpeningVerdict.mistake
        ? p.red
        : null;
    return [
      Text(
        '${mistake.eco == null ? '' : '${mistake.eco} · '}${mistake.opening}',
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 4),
      Text(
        'You played ${mistake.before.fullmoves}$dots ${mistake.san} in '
        '${mistake.count} of your games. It cost '
        '${mistake.loss.round()} points of winning chances.',
        style: muted,
      ),
      const SizedBox(height: 12),
      if (moves.isNotEmpty) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: p.cardBox(),
          child: Text(moves),
        ),
        const SizedBox(height: 12),
      ],
      Container(
        padding: const EdgeInsets.all(12),
        decoration: p.cardBox(accent: accent),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_status, style: theme.textTheme.titleSmall),
            if (_player case final player?) ...[
              const SizedBox(height: 4),
              Text(player.demo.why.text),
            ],
            if (_fix.done && !_fix.clean) ...[
              const SizedBox(height: 4),
              Text('This run does not count as clean.', style: muted),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        _runs >= OpeningFix.runsToLearn
            ? 'Learned'
            : 'Learned: $_runs of ${OpeningFix.runsToLearn} clean runs',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 4,
        children: [
          for (var i = 0; i < OpeningFix.runsToLearn; i++)
            ResultSquare(
              tooltip: 'Run ${i + 1}: ${i < _runs ? 'clean' : 'to come'}',
              outcome: i < _runs ? (p.green, Icons.check) : null,
            ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (_fix.done)
            FilledButton.icon(
              autofocus: true,
              onPressed: _restart,
              icon: const Icon(Icons.replay, size: 18),
              label: const Text('Again'),
            ),
          if (_fix.ready)
            OutlinedButton.icon(
              onPressed: _fix.checking
                  ? null
                  : verdict == OpeningVerdict.mistake
                  ? () => _why(_fix.tried!, a!.replyPv)
                  : () => _why(mistake.played, mistake.replyPv),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text(
                'See why ${verdict == OpeningVerdict.mistake ? a!.san : mistake.san} fails',
              ),
            ),
          if (_fix.ready && !_fix.done)
            OutlinedButton.icon(
              onPressed: () => setState(_fix.giveUp),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: const Text('Give up'),
            ),
        ],
      ),
    ];
  }
}
