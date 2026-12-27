/// One weak opening move: what was played, what is stronger and why, and the
/// line repeated until it is learned.
library;

import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../audio/sounds.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
import '../training/habit_drill.dart' show MoveEvaluator, engineEvaluator;
import '../training/move_explainer.dart' show ExplKind;
import '../training/opening_drill.dart';
import '../training/refutation.dart';
import '../training/training_controller.dart' show MoveFeedback;
import 'board/feedback_board.dart';
import 'services.dart';

/// Opens the fix card for [exit]. Progress is saved in the settings.
Future<void> openOpeningFix(
  BuildContext context,
  BookExit exit,
  String opening,
) async {
  final s = Services.of(context);
  final navigator = Navigator.of(context);
  bool busy() => s.bulk?.running ?? false;
  s.analysis.pauseLive();
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => OpeningFixScreen(
        exit: exit,
        opening: opening,
        evaluate: (fen, mover) async {
          if (busy()) return null;
          try {
            final engine = await s.engine.engine;
            return await engineEvaluator(engine, depth: s.settings.reviewDepth)(
              fen,
              mover,
            );
          } on Object {
            return null;
          }
        },
        runs: s.settings.openingRuns[exit.key] ?? 0,
        onRuns: (n) =>
            unawaited(s.settings.update((st) => st.openingRuns[exit.key] = n)),
        playableUnder: s.settings.thresholds.inaccuracy,
        showCoordinates: s.settings.showCoordinates,
        sound: (x) => unawaited(s.sound?.play(x)),
      ),
    ),
  );
  // A search may still be running; a bulk review's must not be stopped.
  if (!busy()) s.engine.stop();
  s.analysis.resumeLive();
}

(Square, Square)? _squares(Move? m) => m is NormalMove ? (m.from, m.to) : null;

class OpeningFixScreen extends StatefulWidget {
  const OpeningFixScreen({
    super.key,
    required this.exit,
    required this.opening,
    required this.evaluate,
    required this.onRuns,
    this.runs = 0,
    this.playableUnder = 5,
    this.showCoordinates = true,
    this.sound,
  });

  final BookExit exit;
  final String opening;
  final MoveEvaluator evaluate;

  /// Clean runs saved before, and where a new one is reported.
  final int runs;
  final void Function(int runs) onRuns;

  /// Winning-chance points under which the move played is not called a fault.
  final double playableUnder;
  final bool showCoordinates;
  final void Function(Sfx)? sound;

  @override
  State<OpeningFixScreen> createState() => _OpeningFixScreenState();
}

class _OpeningFixScreenState extends State<OpeningFixScreen> {
  FixAdvice? _advice;
  bool _checking = true;

  /// The line being practised; null while the card is shown.
  OpeningFix? _fix;

  /// The move just refused, marked on the board.
  Move? _wrong;
  int _wrongs = 0;
  late int _runs = widget.runs;

  Demo? _demo;
  DemoPlayer? _player;

  BookExit get exit => widget.exit;
  Side get side => exit.before.turn;
  Move get played => Move.parse(exit.game.plies[exit.ply].uci)!;
  bool get costly {
    final a = _advice!;
    return !a.agrees && a.cost >= widget.playableUnder;
  }

  @override
  void initState() {
    super.initState();
    _assess();
  }

  @override
  void dispose() {
    _player?.cancel();
    super.dispose();
  }

  Future<void> _assess() async {
    final a = await assessExit(exit, widget.evaluate);
    if (!mounted) return;
    setState(() {
      _advice = a;
      _checking = false;
      if (a == null) return;
      _demo =
          (costly ? refutationFrom(exit.before, played, a.replyPv) : null) ??
          bestDemo(exit.before, a.bestPv);
    });
  }

  void _retry() {
    setState(() => _checking = true);
    _assess();
  }

  void _showWhy() {
    _player?.cancel();
    final p = DemoPlayer(
      _demo!,
      sound: widget.sound,
      instant: MediaQuery.disableAnimationsOf(context),
    )..play();
    setState(() => _player = p);
  }

  void _practise() {
    _player?.cancel();
    setState(() {
      _player = null;
      _wrong = null;
      _fix = OpeningFix(exit, _advice!.best);
    });
  }

  void _move(NormalMove m) {
    final fix = _fix!;
    final before = fix.position;
    final right = fix.play(m);
    widget.sound?.call(right ? moveSound(before, m) : Sfx.wrong);
    setState(() {
      _wrong = right ? null : m;
      if (!right) _wrongs++;
    });
    if (right && fix.done && fix.clean) {
      setState(() => _runs++);
      widget.onRuns(_runs);
    }
  }

  Widget _board() {
    final fix = _fix;
    final a = _advice;
    if (fix != null) {
      return FeedbackBoard(
        position: fix.position,
        orientation: side,
        showCoordinates: widget.showCoordinates,
        lastMove: _squares(fix.lastMove),
        feedback: _wrong == null ? MoveFeedback.none : MoveFeedback.wrong,
        feedbackId: _wrongs,
        markMove: _squares(_wrong),
        arrow: _wrong == null ? null : _squares(fix.wanted),
        arrowColor: feedbackGreen.withValues(alpha: 0.85),
        onMove: fix.done ? null : _move,
      );
    }
    return FeedbackBoard(
      position: exit.before,
      orientation: side,
      showCoordinates: widget.showCoordinates,
      feedback: a != null && costly ? MoveFeedback.wrong : MoveFeedback.none,
      markMove: _squares(played),
      arrow: a == null || a.agrees ? null : _squares(a.best),
      arrowColor: feedbackGreen.withValues(alpha: 0.85),
      demo: _player,
      onDemoCancel: () => setState(() => _player = null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final board = _board();
    final panel = Container(
      decoration: p.panelBox(),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: _fix == null ? _card(context) : _practice(context),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Fix this opening move')),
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
    );
  }

  List<Widget> _header(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final n = exit.count;
    return [
      Text(
        '${widget.opening} · move ${exit.before.fullmoves}',
        style: theme.textTheme.titleSmall,
      ),
      Text(
        'Played in $n of your games',
        style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
      ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _progress(BuildContext context) => [
    Text(
      _runs >= OpeningFix.runsToLearn
          ? 'Learned'
          : 'Learned: $_runs of ${OpeningFix.runsToLearn} clean runs',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 4,
      children: [
        for (var i = 0; i < OpeningFix.runsToLearn; i++)
          ResultSquare(
            tooltip: 'Run ${i + 1}: ${i < _runs ? 'clean' : 'to come'}',
            outcome: i < _runs
                ? (PlyPalette.of(context).green, Icons.check)
                : null,
          ),
      ],
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _card(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    if (_checking) {
      return [
        ..._header(context),
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        const Text('Checking the move with the engine…'),
      ];
    }
    final a = _advice;
    if (a == null) {
      return [
        ..._header(context),
        const Text(
          'The engine is busy or unavailable, so there is no advice yet.',
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _retry, child: const Text('Try again')),
      ];
    }
    final san = exit.san;
    Widget move(String label, String text, double win, {Color? accent}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: p.cardBox(accent: accent),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                Text(text, style: theme.textTheme.titleLarge),
                Text(
                  '${win.round()}% winning chances',
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        );
    return [
      ..._header(context),
      Row(
        children: [
          move('You play', san, a.playedWin),
          if (!a.agrees) ...[
            const SizedBox(width: 8),
            move(
              'Stronger',
              a.bestSan,
              a.bestWin,
              accent: PlyPalette.of(context).green,
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      Text(
        a.agrees
            ? '$san is the engine\'s choice too. There is nothing to fix.'
            : costly
            ? '$san costs you ${a.cost.round()} points of winning chances.'
            : '$san is playable, but ${a.bestSan} is stronger.',
        style: theme.textTheme.titleSmall,
      ),
      // A generic sentence would only repeat the line above.
      if (!a.agrees &&
          (_demo?.why.kind ?? ExplKind.generic) != ExplKind.generic) ...[
        const SizedBox(height: 4),
        Text(_demo!.why.text),
      ],
      const SizedBox(height: 12),
      if (!a.agrees) ...[
        ..._progress(context),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_demo != null)
              OutlinedButton.icon(
                onPressed: _showWhy,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Show me why'),
              ),
            FilledButton.icon(
              onPressed: _practise,
              icon: const Icon(Icons.track_changes, size: 18),
              label: const Text('Practise until learned'),
            ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _practice(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final fix = _fix!;
    final moves = [
      for (var i = 0; i < fix.line.length; i++)
        '${i.isEven ? '${i ~/ 2 + 1}. ' : ''}${fix.line[i]}',
    ].join(' ');
    return [
      ..._header(context),
      if (moves.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: p.cardBox(),
          child: Text(moves),
        ),
      const SizedBox(height: 12),
      Text(
        fix.done
            ? fix.clean
                  ? 'Clean run.'
                  : 'Done. A run with a slip does not count.'
            : _wrong != null
            ? 'Not that one. Play the move the arrow shows.'
            : 'Your move.',
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 12),
      ..._progress(context),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (fix.done)
            FilledButton.icon(
              autofocus: true,
              onPressed: _practise,
              icon: const Icon(Icons.replay, size: 18),
              label: const Text('Again'),
            ),
          OutlinedButton(
            onPressed: () => setState(() => _fix = null),
            child: const Text('Back to the card'),
          ),
        ],
      ),
    ];
  }
}
