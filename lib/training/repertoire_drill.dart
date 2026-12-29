import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/openings.dart';
import '../chess/chess_game.dart' show standardUci;
import 'habit_drill.dart' show MoveEvaluator;
import 'opening_judge.dart';
import 'repertoire.dart';
import 'repertoire_store.dart';

/// A position to answer in this session, wherever it occurs.
class _Item {
  _Item(this.side, this.key);
  final Side side;
  final String key;

  /// Where it stands in the chapters: another move order or another chapter
  /// is another place, but one question.
  final places = <RepertoireNode>[];

  /// The moves that are right, the recommended one first.
  final moves = <String, RepertoireNode>{};
}

enum RepertoirePhase {
  /// Moves play by themselves: call [RepertoireDrill.advance].
  playing,
  asking,
  checking,

  /// The line is over, its last comment still to read;
  /// [RepertoireDrill.nextLine] goes on.
  lineDone,
  finished,
}

/// What the last try was.
enum RepertoireAnswer { right, otherMove, sound, playable, mistake, unknown }

/// Plays repertoire lines: the opponent's moves by themselves, across every
/// branch, and the player's own where a position is due.
class RepertoireDrill extends ChangeNotifier {
  RepertoireDrill(
    Iterable<(RepertoireChapter, Side)> chapters,
    this.store, {
    this.book,
    this.evaluate,
    bool everything = false,
    int limit = sessionSize,
  }) {
    final fresh = <String>[], due = <String>[], rest = <String>[];
    for (final (c, side) in chapters) {
      for (final n in c.nodes(side)) {
        if (n.position.turn != side) continue;
        final ok = n.movesFor(side);
        if (ok.isEmpty) continue;
        final id = '${side.name} ${n.key}';
        final item = _items.putIfAbsent(id, () => _Item(side, n.key));
        item.places.add(n);
        for (final m in ok) {
          item.moves.putIfAbsent(m.uci!, () => m);
        }
        _sides[c.root] = side;
      }
    }
    for (final MapEntry(key: id, value: i) in _items.entries) {
      final p = store.progressOf(i.side, i.key, i.moves.keys);
      (p == null
              ? fresh
              : store.isDue(p)
              ? due
              : rest)
          .add(id);
    }
    _queue = [
      ...[...due, ...fresh].take(everything ? _items.length : limit),
      if (everything) ...rest,
    ];
    total = _queue.length;
    if (_queue.isEmpty) {
      phase = RepertoirePhase.finished;
      node = RepertoireNode(Chess.initial);
    } else {
      _startLine();
    }
  }

  /// Positions asked in one sitting.
  static const sessionSize = 20;

  final RepertoireStore store;
  final OpeningBook? book;
  final MoveEvaluator? evaluate;

  final _items = <String, _Item>{};
  final _sides = <RepertoireNode, Side>{};

  /// The positions still to answer, in order, and the same for looking up.
  late final List<String> _queue;
  late final Set<String> _waiting = _queue.toSet();

  /// Asked for already in this line, so a missed position waits for another.
  final _asked = <String>{};
  List<RepertoireNode> _path = const [];

  /// Where the line is, and the moves played to get there.
  late RepertoireNode node;
  final line = <RepertoireNode>[];
  Side side = Side.white;
  RepertoirePhase phase = RepertoirePhase.playing;

  /// Positions in this session, and how many are done.
  late final int total;
  int get done => total - _queue.length;
  int right = 0, missed = 0;

  RepertoireAnswer? answer;
  String? message;

  /// The last mistake: the move and what refutes it.
  (NormalMove, OpeningJudgement)? mistake;
  int answerId = 0;

  /// The study's move is on show because the player asked for it.
  bool revealed = false;
  bool _missedHere = false, _held = false, _disposed = false;

  _Item? get _item => _items['${side.name} ${node.key}'];

  /// Never answered before: showing the move is teaching, not giving up.
  bool get isNew {
    final i = _item;
    return i != null && store.progressOf(i.side, i.key, i.moves.keys) == null;
  }

  int get streak {
    final i = _item;
    return i == null
        ? 0
        : store.progressOf(i.side, i.key, i.moves.keys)?.streak ?? 0;
  }

  /// The move the study recommends here.
  RepertoireNode? get recommended => _item?.moves.values.first;

  /// The author's note about the last move, unless it gives the answer away.
  String get note => _givesAway(node) ? '' : node.note;

  /// Something the author wrote or drew waits for the answer.
  bool get noteWaits => _givesAway(node) || shapes.length != node.shapes.length;

  bool get _open =>
      (phase == RepertoirePhase.asking || phase == RepertoirePhase.checking) &&
      !revealed;

  bool _givesAway(RepertoireNode n) =>
      _open &&
      identical(n, node) &&
      _item!.moves.values.any(
        (m) => RegExp(
          '(?<![A-Za-z0-9])'
          '${RegExp.escape(m.san!.replaceAll(RegExp(r'[+#]'), ''))}'
          '(?![A-Za-z0-9])',
        ).hasMatch(n.note),
      );

  /// The author's arrows and squares for the board now; an arrow along the
  /// answer waits.
  List<PgnCommentShape> get shapes => !_open
      ? node.shapes
      : [
          for (final s in node.shapes)
            if (!_item!.moves.keys.any(
              (u) => u.startsWith('${s.from.name}${s.to.name}'),
            ))
              s,
        ];

  void _startLine() {
    _asked.clear();
    final target = _items[_queue.first]!.places.first;
    _path = target.path;
    node = _path.first;
    side = _sides[node]!;
    line.clear();
    phase = RepertoirePhase.playing;
    answer = null;
    message = null;
    _settle();
  }

  bool _pending(RepertoireNode n) {
    final id = '${side.name} ${n.key}';
    return n.position.turn == side &&
        !_asked.contains(id) &&
        _waiting.contains(id);
  }

  bool _pendingBelow(RepertoireNode top) {
    final stack = [top];
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      if (_pending(n)) return true;
      stack.addAll(n.movesFor(side));
    }
    return false;
  }

  /// The move that plays by itself: towards the position this line is for,
  /// else towards any other that is waiting.
  RepertoireNode? get _next {
    final i = _path.indexOf(node);
    if (i >= 0 && i + 1 < _path.length) return _path[i + 1];
    for (final m in node.movesFor(side)) {
      if (_pendingBelow(m)) return m;
    }
    return null;
  }

  /// Stops at a question, or at the end of the line.
  void _settle() {
    if (_pending(node)) {
      phase = RepertoirePhase.asking;
      revealed = _missedHere = _held = false;
    } else if (_next == null) {
      phase = RepertoirePhase.lineDone;
    }
  }

  /// Plays the next move of the line; null when nothing plays by itself now.
  RepertoireNode? advance() {
    if (phase != RepertoirePhase.playing) return null;
    final to = _next!;
    line.add(to);
    node = to;
    _settle();
    notifyListeners();
    return to;
  }

  void nextLine() {
    if (phase != RepertoirePhase.lineDone) return;
    if (_queue.isEmpty) {
      phase = RepertoirePhase.finished;
    } else {
      _startLine();
    }
    notifyListeners();
  }

  /// The player's move. A move of the repertoire is followed, whichever
  /// branch it belongs to.
  Future<void> play(NormalMove move) async {
    if (phase != RepertoirePhase.asking || !node.position.isLegal(move)) return;
    final item = _item!, here = node;
    final uci = standardUci(here.position, move);
    final known = item.moves[uci];
    mistake = null;
    if (known != null) return _pass(item, uci);
    final san = here.position.makeSan(move).$2;
    final marked = here.children
        .where((c) => c.uci == uci && c.mistake)
        .firstOrNull;
    if (marked != null) {
      // The author's own refutation, where the study has it.
      final reply = <String>[];
      for (
        var n = marked.children.firstOrNull;
        n != null;
        n = n.children.firstOrNull
      ) {
        reply.add(n.uci!);
      }
      return _miss(
        item,
        move,
        OpeningJudgement(OpeningVerdict.mistake, san, replyPv: reply),
        '$san is marked as a mistake in this repertoire. Try another move.',
      );
    }
    phase = RepertoirePhase.checking;
    notifyListeners();
    final j = await judgeOpeningMove(
      before: here.position,
      move: move,
      book: book,
      evaluate: evaluate,
    );
    if (_disposed || node != here || phase != RepertoirePhase.checking) return;
    phase = RepertoirePhase.asking;
    switch (j.verdict) {
      case OpeningVerdict.mistake:
        return _miss(
          item,
          move,
          j,
          '$san loses ${j.loss.round()} points of winning chances. Try '
          'another move.',
        );
      case OpeningVerdict.book || OpeningVerdict.best || OpeningVerdict.sound:
        // It names the answer, so the position keeps its place instead of
        // moving up. That is no miss either.
        _held = true;
        answer = RepertoireAnswer.sound;
        message =
            'Playable move, but this repertoire recommends '
            '${recommended!.san}.';
      case OpeningVerdict.playable:
        answer = RepertoireAnswer.playable;
        message =
            '$san is playable, but this repertoire has something better. Try '
            'again.';
      case OpeningVerdict.unknown:
        answer = RepertoireAnswer.unknown;
        message =
            '$san is not in this repertoire. The engine is busy, so kiv '
            'cannot say how good it is. Try another move.';
    }
    answerId++;
    notifyListeners();
  }

  void _miss(_Item item, NormalMove move, OpeningJudgement j, String text) {
    answer = RepertoireAnswer.mistake;
    message = text;
    mistake = (move, j);
    answerId++;
    _fail(item);
    notifyListeners();
  }

  void _fail(_Item item) {
    if (_missedHere) return;
    _missedHere = true;
    missed++;
    store.record(item.side, item.key, [...item.moves.keys], right: false);
  }

  /// Shows the study's move, for the player to play it. For a position seen
  /// before it is a miss; either way it is asked again later.
  void reveal() {
    if (phase != RepertoirePhase.asking || revealed) return;
    final wasNew = isNew;
    revealed = true;
    mistake = null;
    answer = null;
    message = 'Play ${recommended!.san}.';
    if (!wasNew) _fail(_item!);
    notifyListeners();
  }

  void _pass(_Item item, String uci) {
    final id = '${item.side.name} ${item.key}';
    final to = item.moves[uci]!;
    final main = item.moves.keys.first == uci;
    _asked.add(id);
    _queue.remove(id);
    if (_missedHere || revealed) {
      // Until it is found without help.
      _queue.add(id);
    } else {
      _waiting.remove(id);
      right++;
      store.record(
        item.side,
        item.key,
        [...item.moves.keys],
        right: true,
        held: _held,
      );
    }
    final san = to.san!;
    message = main
        ? '$san is right.'
        : '$san is also in this repertoire. Its first choice is '
              '${item.moves.values.first.san}.';
    answer = main ? RepertoireAnswer.right : RepertoireAnswer.otherMove;
    answerId++;
    // The same chapter when it has the move, else the one that does.
    final follow =
        node.children.where((c) => c.uci == uci && !c.mistake).firstOrNull ??
        to;
    if (!_path.contains(follow)) _path = const [];
    line.add(follow);
    node = follow;
    phase = RepertoirePhase.playing;
    _settle();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
