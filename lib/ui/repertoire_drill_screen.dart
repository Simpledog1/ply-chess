import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../audio/sounds.dart';
import '../chess/move_speed.dart';
import '../theme/ply_theme.dart';
import '../training/refutation.dart';
import '../training/repertoire.dart';
import '../training/repertoire_drill.dart';
import '../training/training_controller.dart' show MoveFeedback;
import 'board/board_shape.dart';
import 'board/feedback_board.dart';
import 'opening_fix_screen.dart' show openingEvaluator;
import 'services.dart';
import 'shortcuts.dart';

/// Drills [chapters]: what is due, or [everything] in them.
Future<void> openRepertoireDrill(
  BuildContext context,
  String title,
  List<(RepertoireChapter, Side)> chapters, {
  bool everything = false,
}) {
  final s = Services.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RepertoireDrillScreen(
        title: title,
        create: () => RepertoireDrill(
          chapters,
          s.repertoires,
          book: s.analysis.book,
          evaluate: openingEvaluator(s),
          everything: everything,
        ),
        showCoordinates: s.settings.showCoordinates,
        sound: (x) => unawaited(s.sound?.play(x)),
      ),
    ),
  );
}

Color _shapeColor(CommentShapeColor c) => switch (c) {
  CommentShapeColor.green => BoardColors.shapeGreen,
  CommentShapeColor.red => BoardColors.shapeRed,
  CommentShapeColor.blue => BoardColors.shapeBlue,
  CommentShapeColor.yellow => BoardColors.shapeYellow,
};

(Square, Square)? _squares(String? uci) {
  if (uci == null) return null;
  final m = NormalMove.fromUci(uci);
  return (m.from, m.to);
}

String _numbered(RepertoireNode n) {
  final white = n.position.turn == Side.black;
  final number = n.position.fullmoves - (white ? 0 : 1);
  return '$number${white ? '.' : '…'} ${n.san}';
}

class RepertoireDrillScreen extends StatefulWidget {
  const RepertoireDrillScreen({
    super.key,
    required this.title,
    required this.create,
    this.showCoordinates = true,
    this.sound,
    this.stepDelay = const Duration(milliseconds: 420),
  });

  final String title;

  /// Makes a sitting; called again for "Keep going".
  final RepertoireDrill Function() create;
  final bool showCoordinates;
  final void Function(Sfx)? sound;

  /// The pace of the moves that play by themselves.
  final Duration stepDelay;

  @override
  State<RepertoireDrillScreen> createState() => _RepertoireDrillScreenState();
}

class _RepertoireDrillScreenState extends State<RepertoireDrillScreen> {
  late RepertoireDrill _d = widget.create();
  Timer? _timer;
  DemoPlayer? _player;

  @override
  void initState() {
    super.initState();
    _d.addListener(_changed);
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player?.cancel();
    _d
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    _player?.cancel();
    setState(() => _player = null);
    _schedule();
  }

  /// Plays on by itself. After the player's own move the author's comment
  /// gets time to be read; "Continue" skips the wait.
  void _schedule() {
    _timer?.cancel();
    if (_d.phase != RepertoirePhase.playing) return;
    final mine = _d.line.isNotEmpty && _d.node.position.turn != _d.side;
    final n = _d.node;
    final reading = mine && _d.answer != null
        ? Duration(
            milliseconds: (n.note.length * 35 + (n.shapes.isEmpty ? 0 : 1200))
                .clamp(0, 6000),
          )
        : Duration.zero;
    _timer = Timer(paced(widget.stepDelay) + reading, _advance);
  }

  void _advance() {
    final before = _d.node.position;
    final to = _d.advance();
    if (to != null) {
      widget.sound?.call(moveSound(before, Move.parse(to.uci!)!));
    }
  }

  Future<void> _move(NormalMove m) async {
    final d = _d;
    final before = d.node.position;
    await d.play(m);
    if (!mounted || d != _d) return;
    switch (d.answer) {
      case RepertoireAnswer.right || RepertoireAnswer.otherMove:
        widget.sound?.call(moveSound(before, m));
      case RepertoireAnswer.mistake:
        widget.sound?.call(Sfx.wrong);
      default:
        break;
    }
  }

  void _why() {
    final (move, j) = _d.mistake!;
    final demo = refutationFrom(_d.node.position, move, j.replyPv);
    if (demo == null) return;
    _player?.cancel();
    final p = DemoPlayer(
      demo,
      sound: widget.sound,
      instant: MediaQuery.disableAnimationsOf(context),
    )..play();
    setState(() => _player = p);
  }

  void _again() {
    final old = _d;
    setState(() {
      _d = widget.create()..addListener(_changed);
    });
    old
      ..removeListener(_changed)
      ..dispose();
    _schedule();
  }

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final d = _d;
    final wrong = d.mistake?.$1;
    final board = FeedbackBoard(
      position: d.node.position,
      orientation: d.side,
      showCoordinates: widget.showCoordinates,
      lastMove: _squares(d.node.uci),
      feedback: wrong == null ? MoveFeedback.none : MoveFeedback.wrong,
      feedbackId: d.answerId,
      markMove: wrong == null ? null : (wrong.from, wrong.to),
      arrow: d.revealed && d.phase == RepertoirePhase.asking
          ? _squares(d.recommended?.uci)
          : null,
      arrowColor: feedbackGreen.withValues(alpha: 0.85),
      shapes: [
        for (final s in d.shapes)
          BoardShape(s.from, s.to, _shapeColor(s.color)),
      ],
      onMove: d.phase == RepertoirePhase.asking ? _move : null,
      demo: _player,
      onDemoCancel: () => setState(() => _player = null),
    );
    final panel = Container(
      decoration: p.panelBox(),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: d.phase == RepertoirePhase.finished
            ? _summary(context)
            : _panel(context),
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
          : {
              ...onwardKeys(switch (d.phase) {
                RepertoirePhase.playing => _advance,
                RepertoirePhase.lineDone => d.nextLine,
                RepertoirePhase.finished => () => Navigator.of(
                  context,
                ).maybePop(),
                _ => null,
              }),
              // Showing a new move is teaching; giving up is not a hint.
              hintKey:
                  d.phase == RepertoirePhase.asking && d.isNew && !d.revealed
                  ? d.reveal
                  : null,
            },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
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

  List<Widget> _summary(BuildContext context) {
    final theme = Theme.of(context);
    final d = _d;
    return [
      Text(
        d.total == 0 ? 'Nothing is due' : 'Finished for now',
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Text(
        d.total == 0
            ? 'Every position here comes back when it is time.'
            : '${d.right} of ${d.total} positions answered, '
                  '${d.missed} missed on the way.',
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Close'),
          ),
          if (d.total > 0)
            OutlinedButton(onPressed: _again, child: const Text('Keep going')),
        ],
      ),
    ];
  }

  List<Widget> _panel(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final d = _d;
    final asking = d.phase == RepertoirePhase.asking;
    final status = switch (d.phase) {
      RepertoirePhase.checking => 'Checking your move…',
      RepertoirePhase.asking => 'Your move.',
      RepertoirePhase.lineDone => 'End of this line.',
      _ => 'Playing the line…',
    };
    final accent = switch (d.answer) {
      RepertoireAnswer.right || RepertoireAnswer.otherMove => p.green,
      RepertoireAnswer.mistake => p.red,
      RepertoireAnswer.sound || RepertoireAnswer.playable => p.yellow,
      _ => null,
    };
    final streak = d.streak;
    final notes = <Widget>[];
    var moves = <String>[];
    void flush() {
      if (moves.isEmpty) return;
      notes.add(Text(moves.join('  '), style: theme.textTheme.titleSmall));
      moves = [];
    }

    for (final n in d.line) {
      moves.add(_numbered(n));
      final note = identical(n, d.node) ? d.note : n.note;
      if (note.isEmpty) continue;
      flush();
      notes.add(
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: Text(note, style: theme.textTheme.bodyMedium),
        ),
      );
    }
    flush();
    return [
      Text(
        '${d.done} of ${d.total} positions done',
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: d.done / d.total,
        minHeight: 4,
        backgroundColor: p.line,
        borderRadius: BorderRadius.circular(controlRadius),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: p.cardBox(accent: accent),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (d.message != null) ...[
              Text(d.message!, style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
            ],
            if (_player case final player?) ...[
              Text(player.demo.why.text),
              const SizedBox(height: 4),
            ],
            Text(status),
            if (asking) ...[
              const SizedBox(height: 4),
              Text(
                d.isNew
                    ? 'New position'
                    : streak == 0
                    ? 'Seen before'
                    : 'Right $streak ${streak == 1 ? 'time' : 'times'} in a row',
                style: muted,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (d.phase == RepertoirePhase.playing)
            FilledButton.icon(
              onPressed: _advance,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: const Text('Continue'),
            ),
          if (d.phase == RepertoirePhase.lineDone)
            FilledButton.icon(
              autofocus: true,
              onPressed: d.nextLine,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(d.done < d.total ? 'Next line' : 'Finish'),
            ),
          if (asking && (d.mistake?.$2.replyPv.isNotEmpty ?? false))
            OutlinedButton.icon(
              onPressed: _why,
              icon: const Icon(Icons.play_arrow, size: 18),
              label: Text('See why ${d.mistake!.$2.san} fails'),
            ),
          if (asking && !d.revealed)
            Tooltip(
              message: d.isNew
                  ? 'You have not seen this position yet: it is asked again '
                        'later'
                  : 'Counts as missed; the position is asked again later',
              child: OutlinedButton.icon(
                onPressed: d.reveal,
                icon: Icon(
                  d.isNew ? Icons.visibility_outlined : Icons.flag_outlined,
                  size: 18,
                ),
                label: Text(d.isNew ? 'Show me the move' : 'Give up'),
              ),
            ),
        ],
      ),
      if (_intro case final intro when intro.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(intro, style: theme.textTheme.bodyMedium),
      ],
      if (notes.isNotEmpty) ...[const SizedBox(height: 16), ...notes],
      if (d.noteWaits)
        Text(
          'The author\'s hint for this position shows after your answer.',
          style: muted,
        ),
    ];
  }

  /// The author's introduction to the chapter.
  String get _intro {
    final root = _d.node.path.first;
    return identical(root, _d.node) ? _d.note : root.note;
  }
}
