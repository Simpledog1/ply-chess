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

/// One position from the player's own game, as a puzzle, with how well it is
/// known. Your blunders and the habit drills share it: a result in one counts
/// in the other.
class Blunder {
  Blunder(
    this.puzzle,
    this.played, {
    this.step = 1,
    required this.due,
    this.habit,
    this.first,
    this.loss,
    this.playedAt,
    this.triedAt,
    this.solvedAt,
    this.retired = false,
    this.gameId,
    this.ply,
  });

  final Puzzle puzzle;

  /// The move actually played in the game, in SAN.
  final String played;

  /// Which rest of [BlunderStore.restDays] the next clean solve earns: 0
  /// after a miss, 1 for a position never missed. Past the last one it is
  /// learned.
  int step;
  DateTime due;

  /// Learned, or set aside with "I know this": not asked again unless it is
  /// missed somewhere.
  bool retired;

  /// Set for a position known only from a habit drill
  /// ([HabitPosition.toMeta]), because it was no mistake or blunder: Your
  /// blunders does not ask it.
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

  /// When it was last practised, and when a solve last earned it a rest (null
  /// after a miss). Extra practice of a resting position changes only the
  /// first.
  DateTime? triedAt, solvedAt;

  bool get missed => step == 0;

  /// The same position under [other]'s content, keeping this progress.
  Blunder _as(Blunder other) => Blunder(
    other.puzzle,
    other.played,
    step: step,
    due: due,
    habit: other.habit,
    first: first ?? other.first,
    loss: other.loss,
    playedAt: other.playedAt,
    triedAt: triedAt,
    solvedAt: solvedAt,
    retired: retired,
    gameId: other.gameId,
    ply: other.ply,
  );

  Map<String, dynamic> toJson() => {
    'p': puzzle.toJson(),
    'played': played,
    'step': step,
    'due': due.toIso8601String(),
    'habit': ?habit,
    'first': ?first?.toJson(),
    'loss': ?loss,
    'played_at': ?playedAt?.toIso8601String(),
    'tried_at': ?triedAt?.toIso8601String(),
    'solved_at': ?solvedAt?.toIso8601String(),
    if (retired) 'retired': true,
    'g': ?gameId,
    'ply': ?ply,
  };

  factory Blunder.fromJson(Map<String, dynamic> j) {
    final b = Blunder._read(j);
    if (j['step'] == null) b._upgrade(j['box'] as int);
    return b;
  }

  /// Up to 1.10 a position had a box: how often in a row it was solved, for
  /// rests of 1, 3, 7, 21 and 60 days.
  void _upgrade(int box) {
    if (box == 0) {
      // Never tried, unless something says so. A position from a drill or
      // from "Learn from your mistakes" (which has no loss) was missed.
      if (triedAt != null || first != null || habit != null || loss == null) {
        step = 0;
        triedAt ??= due;
      }
      return;
    }
    step = const [1, 1, 2, 3, 3][math.min(box, 5) - 1];
    triedAt ??= due.subtract(
      Duration(days: const [1, 3, 7, 21, 60][math.min(box, 5) - 1]),
    );
    solvedAt = triedAt;
  }

  factory Blunder._read(Map<String, dynamic> j) => Blunder(
    Puzzle.fromJson(j['p'] as Map<String, dynamic>),
    j['played'] as String,
    step: j['step'] as int? ?? 1,
    due: DateTime.parse(j['due'] as String),
    habit: (j['habit'] as Map?)?.cast<String, dynamic>(),
    first: j['first'] == null
        ? null
        : Attempt.fromJson(j['first'] as Map<String, dynamic>),
    loss: (j['loss'] as num?)?.toDouble(),
    playedAt: DateTime.tryParse(j['played_at'] as String? ?? ''),
    triedAt: DateTime.tryParse(j['tried_at'] as String? ?? ''),
    solvedAt: DateTime.tryParse(j['solved_at'] as String? ?? ''),
    retired: j['retired'] == true,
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

  /// By [_keyOf]: one record per position, whoever asks.
  final _items = <String, Blunder>{};

  /// The position in an id such as `own:<fen>` or `habit:domino:<fen>`.
  static String _keyOf(String id) => id.substring(id.lastIndexOf(':') + 1);

  /// The most positions Today asks for in a day, however many are due.
  static const dailyLimit = 12;

  /// Days a position rests after a clean solve: 1 after a miss, else 7, then
  /// 21, then 60. The clean solve after that retires it.
  static const restDays = [1, 7, 21, 60];

  /// Positions from analysed games (solved by finding the best move).
  /// Retired ones are not counted.
  int get length => _active(habit: false).length;

  /// Habit-drill positions that are no blunders.
  int get habitLength => _active(habit: true).length;

  Iterable<Blunder> _active({required bool habit}) =>
      _items.values.where((b) => !b.retired && (b.habit != null) == habit);

  Blunder? byId(String id) => _items[_keyOf(id)];

  /// Whether the position [fen] needs no practice now: solved and still
  /// resting, learned, or set aside with "I know this".
  bool settled(String fen) {
    final b = _items[fen];
    return b != null &&
        (b.retired || b.solvedAt != null && b.due.isAfter(_now()));
  }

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
        .where(
          (b) =>
              b.habit == null &&
              b.solvedAt != null &&
              sameDay(b.solvedAt!, now) &&
              (b.retired || b.due.isAfter(now)),
        )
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
      for (final b in _active(habit: habit))
        if (!b.due.isAfter(now)) b,
    ]..sort((a, b) => a.due.compareTo(b.due));
  }

  DateTime? get nextDue =>
      _active(habit: false)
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
      final old = byId(id);
      if (best == null ||
          !pos.isLegal(best) ||
          old != null && old.habit == null) {
        continue;
      }
      final b = Blunder(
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
      // So far only a habit drill knew it.
      _items[_keyOf(id)] = old?._as(b) ?? b;
      added = true;
    }
    if (added && write) await save();
  }

  /// Records the answer to a position of a habit drill: a miss, unless
  /// [clean]. A blunder drilled this way counts in Your blunders too.
  Future<void> addHabit(HabitPosition p, {bool clean = false}) async {
    if (_ensure(p, mistake: false)) {
      await record(p.blunderId, firstTry: clean);
    }
  }

  /// The same for "Learn from your mistakes": the position belongs to the
  /// other blunders from the player's games.
  Future<void> addMistake(HabitPosition p, {bool clean = false}) async {
    if (_ensure(p, mistake: true)) {
      await record(mistakeId(p), firstTry: clean);
    }
  }

  /// Takes [p] out of practice, here and in the habit drills. Returns what
  /// undoes it, or null when the position can't be kept.
  Future<void> Function()? retire(HabitPosition p, {bool mistake = false}) {
    final before = _snapshot(p.blunderId);
    return _ensure(p, mistake: mistake) ? _retire(p.blunderId, before) : null;
  }

  /// The same for the kept position [id].
  Future<void> Function()? retireId(String id) =>
      byId(id) == null ? null : _retire(id, _snapshot(id));

  Blunder? _snapshot(String id) {
    final b = byId(id);
    return b == null ? null : Blunder.fromJson(b.toJson());
  }

  Future<void> Function() _retire(String id, Blunder? before) {
    byId(id)!.retired = true;
    save();
    return () {
      before == null ? _items.remove(_keyOf(id)) : _items[_keyOf(id)] = before;
      return save();
    };
  }

  static String mistakeId(HabitPosition p) => 'own:${p.fen}';

  /// Makes sure [p] has a record, as a blunder or a habit position. False for
  /// a first move: a puzzle needs the opponent's move before it.
  bool _ensure(HabitPosition p, {required bool mistake}) {
    final id = mistake ? mistakeId(p) : p.blunderId;
    final old = byId(id);
    if (old != null && (old.habit == null || !mistake)) return true;
    final prev = p.prevFen, prevUci = p.prevUci;
    if (prev == null || prevUci == null) return false;
    final best = mistake
        ? standardUci(
            Chess.fromSetup(Setup.parseFen(p.fen)),
            Move.parse(p.bestUci)!,
          )
        : p.bestUci;
    final b = Blunder(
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
      habit: mistake ? null : p.toMeta(),
    );
    _items[_keyOf(id)] = old?._as(b) ?? b;
    return true;
  }

  /// A clean first-try solve, without a hint, earns a due position its next
  /// rest; solving one that is still resting is extra practice and changes
  /// nothing. Anything else brings it straight back. [attempt] is kept when
  /// it is the first one.
  Future<void> record(
    String id, {
    required bool firstTry,
    Attempt? attempt,
  }) async {
    final b = byId(id);
    if (b == null) return;
    final now = _now();
    // After a habit drill it is no first try any more.
    if (b.triedAt == null) b.first ??= attempt;
    b.triedAt = now;
    if (!firstTry) {
      b
        ..step = 0
        ..due = now
        ..solvedAt = null
        ..retired = false;
    } else if (!b.retired && !b.due.isAfter(now)) {
      b.solvedAt = now;
      if (b.step < restDays.length) {
        b.due = now.add(Duration(days: restDays[b.step++]));
      } else {
        b.retired = true;
      }
    }
    await save();
  }

  void _load() {
    if (!_file.existsSync()) return;
    try {
      final j = jsonDecode(_file.readAsStringSync()) as List;
      for (final e in j) {
        final b = Blunder.fromJson(e as Map<String, dynamic>);
        final key = _keyOf(b.puzzle.id), old = _items[key];
        _items[key] = old == null ? b : _merge(old, b);
      }
    } catch (e) {
      // Keep the unreadable file aside instead of overwriting it.
      debugPrint('kiv: could not read ${_file.path}: $e');
      _file.renameSync('${_file.path}.bad');
    }
  }

  /// Up to 1.10 a habit drill kept its own record of a blunder. The one that
  /// asks for the position sooner counts: a miss before a rest, then the
  /// earlier date. One that was never tried says nothing.
  static Blunder _merge(Blunder a, Blunder b) {
    int urgency(Blunder x) => x.retired
        ? 3
        : x.triedAt == null
        ? 2
        : x.missed
        ? 0
        : 1;
    final d = urgency(a) - urgency(b);
    final keep = d < 0 || d == 0 && !a.due.isAfter(b.due) ? a : b;
    final first = a.first ?? b.first;
    return keep._as(a.habit == null ? a : b)..first = first;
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
