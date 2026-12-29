import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart'
    show Chess, Move, NormalMove, Position, Role, Setup;
import 'package:flutter/foundation.dart';

import '../analysis/review.dart';
import '../chess/chess_game.dart';
import 'puzzle.dart';
import 'remediation.dart';
import 'today.dart' show sameDay;
import 'training_store.dart' show Attempt;

/// One position from the player's own game where they went wrong, as a puzzle.
class Blunder {
  Blunder(
    this.puzzle,
    this.played, {
    this.box = 0,
    required this.due,
    this.habit,
    this.first,
    this.loss,
    this.playedAt,
    this.triedAt,
    this.gameId,
    this.ply,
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

  /// The first recorded try, for the theme statistics: later tries test
  /// memory of the position.
  Attempt? first;

  /// How many percentage points of winning chances the mistake cost, and when
  /// the game was played, to put recent and costly ones first. Null for
  /// positions saved before these were kept.
  final double? loss;
  final DateTime? playedAt;

  /// The saved game it comes from and the index of the move there; null for
  /// positions saved before these were kept.
  final String? gameId;
  final int? ply;

  /// When it was last practised, for the daily queue.
  DateTime? triedAt;

  Map<String, dynamic> toJson() => {
    'p': puzzle.toJson(),
    'played': played,
    'box': box,
    'due': due.toIso8601String(),
    'habit': ?habit,
    'first': ?first?.toJson(),
    'loss': ?loss,
    'played_at': ?playedAt?.toIso8601String(),
    'tried_at': ?triedAt?.toIso8601String(),
    'g': ?gameId,
    'ply': ?ply,
  };

  factory Blunder.fromJson(Map<String, dynamic> j) => Blunder(
    Puzzle.fromJson(j['p'] as Map<String, dynamic>),
    j['played'] as String,
    box: j['box'] as int,
    due: DateTime.parse(j['due'] as String),
    habit: (j['habit'] as Map?)?.cast<String, dynamic>(),
    first: j['first'] == null
        ? null
        : Attempt.fromJson(j['first'] as Map<String, dynamic>),
    loss: (j['loss'] as num?)?.toDouble(),
    playedAt: DateTime.tryParse(j['played_at'] as String? ?? ''),
    triedAt: DateTime.tryParse(j['tried_at'] as String? ?? ''),
    gameId: j['g'] as String?,
    ply: j['ply'] as int?,
  );
}

/// Puzzle themes for the position before the mistake [m], where [best] was the
/// move to find. They follow the Insights areas, so a result here counts
/// towards the same area as the mistake did.
/// shortcut: hanging pieces and mates are the only tactics recognised; add
/// forks and pins once there is a detector for them.
List<String> _themesOf(MoveReview m, Position pos, Move best) {
  final to = best is NormalMove ? best.to : null;
  final target = to == null ? null : pos.board.pieceAt(to);
  return [
    m.phase.name,
    if (m.tags.contains(MoveTag.missedMate)) 'mate',
    if (target != null &&
        target.color != pos.turn &&
        target.role != Role.pawn &&
        pos.board.attacksTo(to!, pos.turn.opposite).isEmpty)
      'hangingPiece',
    if (m.winBefore >= 20 && m.winBefore < 40) 'defensiveMove',
    if (m.winBefore >= 70) 'advantage',
    if (m.phase == Phase.middlegame &&
        !m.bestIsForcing &&
        m.winBefore >= 35 &&
        m.winBefore <= 65)
      'quietMove',
  ];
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

  /// The most positions Today asks for in a day, however many are due.
  static const dailyLimit = 12;

  /// Days until a position comes back, by how often it was solved in a row.
  static const _days = [1, 3, 7, 21, 60];

  /// Positions from analysed games (solved by finding the best move).
  int get length => _items.values.where((b) => b.habit == null).length;

  /// Positions from failed habit drills.
  int get habitLength => _items.values.where((b) => b.habit != null).length;
  Blunder? byId(String id) => _items[id];

  /// The first recorded try at each position from an analysed game.
  Iterable<Attempt> get firstAttempts => [
    for (final b in _items.values)
      if (b.habit == null) ?b.first,
  ];

  /// Positions to practise now, the longest-waiting first.
  List<Blunder> get due => _dueOf(habit: false);

  /// Positions of the daily queue solved so far today.
  int get doneToday {
    final now = _now();
    return _items.values
        .where((b) => b.habit == null && _triedToday(b) && b.due.isAfter(now))
        .length;
  }

  bool _triedToday(Blunder b) =>
      b.triedAt != null && sameDay(b.triedAt!, _now());

  /// What is left of today's queue: at most [dailyLimit] positions a day,
  /// recent and costly mistakes first. One failed today keeps its place, so
  /// trying again never brings in more than the limit.
  List<Blunder> get today => _queue(dailyLimit - doneToday);

  /// The next positions for a player who wants more than today's queue.
  List<Blunder> get more => _queue(dailyLimit);

  List<Blunder> _queue(int size) {
    if (size <= 0) return const [];
    final now = _now();
    // The points lost, halved for every 30 days since the game.
    double weight(Blunder b) {
      final age = now
          .difference(b.playedAt ?? b.puzzle.importedAt ?? now)
          .inDays;
      return (b.loss ?? 10) * math.pow(0.5, math.max(0, age) / 30);
    }

    final ranked = [for (final b in due) (_triedToday(b) ? 0 : 1, weight(b), b)]
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : b.$2.compareTo(a.$2));
    return [for (final r in ranked.take(size)) r.$3];
  }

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
  /// their progress. For many games in a row pass [write] false and call
  /// [save] once at the end.
  Future<void> addFrom(
    ChessGame game,
    Iterable<MoveReview> mistakes,
    GameReview review, {
    DateTime? playedAt,
    String? gameId,
    bool write = true,
  }) async {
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
          themes: _themesOf(m, pos, best),
          importedAt: _now(),
        ),
        m.san,
        due: _now(),
        loss: m.loss,
        playedAt: playedAt,
        gameId: gameId,
        ply: gameId == null ? null : m.ply,
      );
      added = true;
    }
    if (added && write) await save();
  }

  /// Keeps a position the player failed in a habit drill, to come back until
  /// it sticks. A position already kept starts over.
  Future<void> addHabit(HabitPosition p) =>
      _keep(p.blunderId, p, p.bestUci, p.toMeta());

  /// Keeps a position the player got wrong in "Learn from your mistakes" with
  /// the other blunders from their games ([addFrom] uses the same id, so a
  /// position is never kept twice). One already kept starts over.
  Future<void> addMistake(HabitPosition p) {
    final pos = Chess.fromSetup(Setup.parseFen(p.fen));
    return _keep(
      mistakeId(p),
      p,
      standardUci(pos, Move.parse(p.bestUci)!),
      null,
    );
  }

  static String mistakeId(HabitPosition p) => 'own:${p.fen}';

  /// Nothing is kept for a first move: a puzzle needs the opponent's move
  /// before it.
  Future<void> _keep(
    String id,
    HabitPosition p,
    String best,
    Map<String, dynamic>? habit,
  ) async {
    final prev = p.prevFen, prevUci = p.prevUci;
    if (prev == null || prevUci == null) return;
    if (_items.containsKey(id)) return record(id, firstTry: false);
    _items[id] = Blunder(
      Puzzle(
        id: id,
        source: 'own',
        fen: prev,
        moves: [prevUci, best],
        rating: 0,
        themes: const [],
        importedAt: _now(),
      ),
      p.playedSan,
      due: _now(),
      habit: habit,
    );
    await save();
  }

  /// A first-try solve pushes the position further away; anything else brings
  /// it straight back. [attempt] is kept when it is the first one.
  Future<void> record(
    String id, {
    required bool firstTry,
    Attempt? attempt,
  }) async {
    final b = _items[id];
    if (b == null) return;
    b.first ??= attempt;
    b.triedAt = _now();
    if (firstTry) {
      b.due = _now().add(Duration(days: _days[b.box]));
      if (b.box < _days.length - 1) b.box++;
    } else {
      b.box = 0;
      b.due = _now();
    }
    await save();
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
      debugPrint('kiv: could not read ${_file.path}: $e');
      _file.renameSync('${_file.path}.bad');
    }
  }

  Future<void> _writing = Future.value();

  /// Writes one at a time, through a temporary file.
  Future<void> save() {
    notifyListeners();
    final text = jsonEncode([for (final b in _items.values) b.toJson()]);
    return _writing = _writing.then((_) async {
      try {
        final tmp = File('${_file.path}.tmp');
        await tmp.writeAsString(text);
        await tmp.rename(_file.path);
      } catch (e) {
        debugPrint('kiv: could not save blunders: $e');
      }
    });
  }
}
