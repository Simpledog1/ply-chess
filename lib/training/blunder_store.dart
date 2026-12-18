import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter/foundation.dart';

import '../analysis/review.dart';
import '../chess/chess_game.dart';
import 'puzzle.dart';
import 'remediation.dart';

/// One position from the player's own game where they went wrong, as a puzzle.
class Blunder {
  Blunder(
    this.puzzle,
    this.played, {
    this.box = 0,
    required this.due,
    this.habit,
  });

  final Puzzle puzzle;

  /// The move actually played in the game, in SAN.
  final String played;

  /// Solved first try this many times in a row.
  int box;
  DateTime due;

  /// Set for a position from a failed habit drill ([HabitPosition.toMeta]):
  /// it is practised with the habit drill's grading, not exact-move puzzles.
  final Map<String, dynamic>? habit;

  Map<String, dynamic> toJson() => {
    'p': puzzle.toJson(),
    'played': played,
    'box': box,
    'due': due.toIso8601String(),
    'habit': ?habit,
  };

  factory Blunder.fromJson(Map<String, dynamic> j) => Blunder(
    Puzzle.fromJson(j['p'] as Map<String, dynamic>),
    j['played'] as String,
    box: j['box'] as int,
    due: DateTime.parse(j['due'] as String),
    habit: (j['habit'] as Map?)?.cast<String, dynamic>(),
  );
}

/// The player's own blunders, saved on this PC and brought back at growing
/// intervals until they stick.
class BlunderStore extends ChangeNotifier {
  BlunderStore(Directory dir, {DateTime Function()? clock})
    : _file = File('${dir.path}/blunders.json'),
      _now = clock ?? DateTime.now {
    _load();
  }

  final File _file;
  final DateTime Function() _now;
  final _items = <String, Blunder>{};

  /// Days until a position comes back, by how often it was solved in a row.
  static const _days = [1, 3, 7, 21, 60];

  /// Positions from analysed games (solved by finding the best move).
  int get length => _items.values.where((b) => b.habit == null).length;

  /// Positions from failed habit drills.
  int get habitLength => _items.values.where((b) => b.habit != null).length;
  Blunder? byId(String id) => _items[id];

  /// Positions to practise now, the longest-waiting first.
  List<Blunder> get due => _dueOf(habit: false);

  /// Habit-drill positions to practise now.
  List<Blunder> get dueHabit => _dueOf(habit: true);

  List<Blunder> _dueOf({required bool habit}) {
    final now = _now();
    return [
      for (final b in _items.values)
        if ((b.habit != null) == habit && !b.due.isAfter(now)) b,
    ]..sort((a, b) => a.due.compareTo(b.due));
  }

  DateTime? get nextDue => _items.values
      .where((b) => b.habit == null)
      .map((b) => b.due)
      .fold<DateTime?>(null, (m, d) => m == null || d.isBefore(m) ? d : m);

  /// Adds the [mistakes] of a reviewed [game]. Positions already saved keep
  /// their progress.
  Future<void> addFrom(
    ChessGame game,
    Iterable<MoveReview> mistakes,
    GameReview review,
  ) async {
    var added = false;
    for (final m in mistakes) {
      // A puzzle opens with the opponent's move, so there must be one.
      if (m.ply == 0) continue;
      final pos = game.positionAt(m.ply);
      final uci = review.positions[m.ply]?.bestMove;
      final best = uci == null ? null : Move.parse(uci);
      final id = 'own:${pos.fen}';
      if (best == null || !pos.isLegal(best) || _items.containsKey(id)) {
        continue;
      }
      _items[id] = Blunder(
        Puzzle(
          id: id,
          source: 'own',
          fen: game.positionAt(m.ply - 1).fen,
          moves: [game.plies[m.ply - 1].uci, standardUci(pos, best)],
          rating: 0,
          themes: const [],
          importedAt: _now(),
        ),
        m.san,
        due: _now(),
      );
      added = true;
    }
    if (added) await _save();
  }

  /// Keeps a position the player failed in a habit drill, to come back until
  /// it sticks. A position already kept starts over. Nothing is kept for a
  /// first move (a puzzle needs the opponent's move before it).
  Future<void> addHabit(HabitPosition p) async {
    final prev = p.prevFen, prevUci = p.prevUci;
    if (prev == null || prevUci == null) return;
    final id = 'habit:${p.habit.name}:${p.fen}';
    final old = _items[id];
    if (old != null) return record(id, firstTry: false);
    _items[id] = Blunder(
      Puzzle(
        id: id,
        source: 'own',
        fen: prev,
        moves: [prevUci, p.bestUci],
        rating: 0,
        themes: const [],
        importedAt: _now(),
      ),
      p.playedSan,
      due: _now(),
      habit: p.toMeta(),
    );
    await _save();
  }

  /// A first-try solve pushes the position further away; anything else brings
  /// it straight back.
  Future<void> record(String id, {required bool firstTry}) async {
    final b = _items[id];
    if (b == null) return;
    if (firstTry) {
      b.due = _now().add(Duration(days: _days[b.box]));
      if (b.box < _days.length - 1) b.box++;
    } else {
      b.box = 0;
      b.due = _now();
    }
    await _save();
  }

  void _load() {
    if (!_file.existsSync()) return;
    try {
      final j = jsonDecode(_file.readAsStringSync()) as List;
      for (final e in j) {
        final b = Blunder.fromJson(e as Map<String, dynamic>);
        _items[b.puzzle.id] = b;
      }
    } catch (e) {
      // Keep the unreadable file aside instead of overwriting it.
      debugPrint('Ply: could not read ${_file.path}: $e');
      _file.renameSync('${_file.path}.bad');
    }
  }

  Future<void> _writing = Future.value();

  /// Writes one at a time, through a temporary file.
  Future<void> _save() {
    notifyListeners();
    final text = jsonEncode([for (final b in _items.values) b.toJson()]);
    return _writing = _writing.then((_) async {
      try {
        final tmp = File('${_file.path}.tmp');
        await tmp.writeAsString(text);
        await tmp.rename(_file.path);
      } catch (e) {
        debugPrint('Ply: could not save blunders: $e');
      }
    });
  }
}
