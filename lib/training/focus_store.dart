import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../analysis/habits.dart';
import '../analysis/stats.dart';
import '../storage/game_store.dart';

enum FocusStatus { active, improved, resolved, dropped }

/// A habit the player chose to work on, with the rate it had at the start.
/// Only games played after [startedAt] count as progress.
class Focus {
  Focus({
    required this.habit,
    required this.key,
    required this.startedAt,
    required this.baselineRate,
    required this.baselineHits,
    required this.baselineExposure,
    required this.baselineGames,
    required this.baselineCompRate,
    this.drillsCompleted = 0,
    this.status = FocusStatus.active,
    this.finishedAt,
  });

  final HabitId habit;
  final String key;
  final DateTime startedAt;
  final double baselineRate;
  final int baselineHits, baselineExposure, baselineGames;

  /// The comparison moves' rate at the start: "back to normal" means this.
  final double baselineCompRate;
  int drillsCompleted;
  FocusStatus status;
  DateTime? finishedAt;

  String get id => '${habit.name}|$key';

  Map<String, dynamic> toJson() => {
    'habit': habit.name,
    'key': key,
    'startedAt': startedAt.toIso8601String(),
    'rate': baselineRate,
    'hits': baselineHits,
    'exposure': baselineExposure,
    'games': baselineGames,
    'comp': baselineCompRate,
    'drills': drillsCompleted,
    'status': status.name,
    'finishedAt': ?finishedAt?.toIso8601String(),
  };

  factory Focus.fromJson(Map<String, dynamic> j) => Focus(
    habit: HabitId.values.byName(j['habit'] as String),
    key: j['key'] as String,
    startedAt: DateTime.parse(j['startedAt'] as String),
    baselineRate: (j['rate'] as num).toDouble(),
    baselineHits: j['hits'] as int,
    baselineExposure: j['exposure'] as int,
    baselineGames: j['games'] as int,
    baselineCompRate: (j['comp'] as num).toDouble(),
    drillsCompleted: j['drills'] as int? ?? 0,
    status: FocusStatus.values.byName(j['status'] as String),
    finishedAt: j['finishedAt'] == null
        ? null
        : DateTime.parse(j['finishedAt'] as String),
  );
}

/// New games needed before anything is said, and before "resolved".
const focusMinGames = 5;
const focusResolveGames = 8;

enum FocusState { gathering, noChange, improved, resolved }

/// How a focus is going, from the games played since it started.
class FocusProgress {
  FocusProgress(this.focus, this.state, this.newGames, this.exposed, this.hits);
  final Focus focus;
  final FocusState state;
  final int newGames, exposed, hits;

  double get rate => exposed == 0 ? 0 : hits / exposed;

  String get line {
    final f = focus;
    final drills =
        '${f.drillsCompleted} drill${f.drillsCompleted == 1 ? '' : 's'} done';
    if (state == FocusState.gathering) {
      return '${f.habit.label}: ${newGames.clamp(0, focusMinGames)} of '
          '$focusMinGames new games so far · $drills';
    }
    String pct(double r) => '${(r * 100).round()}%';
    return '${f.habit.label}: ${pct(f.baselineRate)} → ${pct(rate)} over '
        '$newGames new games · $drills';
  }
}

/// When [g] was started (UTC), from its headers; a game with only a date
/// counts as played at the start of that day.
({DateTime at, bool exact})? _startOf(SavedGame g) {
  final d = g.headers['UTCDate'] ?? g.headers['Date'];
  final m = d == null
      ? null
      : RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})$').firstMatch(d);
  if (m == null) return null;
  final t = RegExp(r'^(\d{2}):(\d{2}):(\d{2})$')
      .firstMatch(g.headers['UTCTime'] ?? '');
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), day = int.parse(m[3]!);
  return t == null
      ? (at: DateTime.utc(y, mo, day), exact: false)
      : (
          at: DateTime.utc(
            y,
            mo,
            day,
            int.parse(t[1]!),
            int.parse(t[2]!),
            int.parse(t[3]!),
          ),
          exact: true,
        );
}

/// Whether [g] was played after [t]. A game known only by its date has to be
/// on a later day.
bool playedAfter(SavedGame g, DateTime t) {
  final s = _startOf(g);
  if (s == null) return false;
  final u = t.toUtc();
  return s.exact
      ? s.at.isAfter(u)
      : s.at.isAfter(DateTime.utc(u.year, u.month, u.day));
}

/// Compares the focus habit in the games played since it started with the
/// rate it began at. [games] is every analysed game with its observations.
FocusProgress focusProgress(Focus f, Iterable<(SavedGame, GameHabits)> games) {
  final post = [
    for (final (g, h) in games)
      if (playedAfter(g, f.startedAt)) (g.id, h),
  ];
  final stat = aggregateHabits(post)
      .where((s) => s.habit == f.habit && s.key == f.key)
      .firstOrNull;
  final exposed = stat?.exposed ?? 0, hits = stat?.hits ?? 0;
  FocusProgress at(FocusState s) =>
      FocusProgress(f, s, post.length, exposed, hits);
  // Enough games, and enough of the situation in them to compare.
  final expected = f.baselineGames == 0
      ? 0.0
      : f.baselineExposure / f.baselineGames * post.length;
  final enough =
      post.length >= focusMinGames &&
      exposed >= (expected * 0.5).clamp(5, double.infinity);
  if (!enough) return at(FocusState.gathering);
  final better = clearlyLower(
    hits,
    exposed,
    f.baselineHits,
    f.baselineExposure,
  );
  if (!better) return at(FocusState.noChange);
  final normal = hits / exposed <= f.baselineCompRate * 1.1;
  return at(
    post.length >= focusResolveGames && normal
        ? FocusState.resolved
        : FocusState.improved,
  );
}

/// The habit being worked on and the ones already finished, kept in
/// `focus.json` (written through a temporary file). With no folder it only
/// lives in memory.
class FocusStore extends ChangeNotifier {
  FocusStore([this.dir, DateTime Function()? clock])
    : _now = clock ?? DateTime.now {
    _load();
  }

  final Directory? dir;
  final DateTime Function() _now;
  Focus? active;
  final history = <Focus>[];

  File? get _file => dir == null
      ? null
      : File('${dir!.path}${Platform.pathSeparator}focus.json');

  /// Ids (`habit|key`) not to suggest again: finished or set aside.
  Set<String> get finished => {for (final f in history) f.id};

  /// Starts working on [s], remembering the rate it has now. [reviewedGames]
  /// is how many games that rate comes from.
  Future<Focus> start(HabitStat s, int reviewedGames) async {
    if (active != null) await drop();
    final f = Focus(
      habit: s.habit,
      key: s.key,
      startedAt: _now(),
      baselineRate: s.rate,
      baselineHits: s.hits,
      baselineExposure: s.exposed,
      baselineGames: reviewedGames,
      baselineCompRate: s.compRate,
    );
    active = f;
    await _save();
    return f;
  }

  /// A finished drill on the focus habit.
  Future<void> drillDone(HabitId habit) async {
    final f = active;
    if (f == null || f.habit != habit) return;
    f.drillsCompleted++;
    await _save();
  }

  /// Stops working on the current habit without calling it solved.
  Future<void> drop() async {
    final f = active;
    if (f == null) return;
    f
      ..status = FocusStatus.dropped
      ..finishedAt = _now();
    history.add(f);
    active = null;
    await _save();
  }

  /// Re-checks the active focus against [games]; remembers a change of state.
  Future<FocusProgress?> refresh(
    Iterable<(SavedGame, GameHabits)> games,
  ) async {
    final f = active;
    if (f == null) return null;
    final p = focusProgress(f, games);
    if (p.state == FocusState.resolved) {
      f
        ..status = FocusStatus.resolved
        ..finishedAt = _now();
      history.add(f);
      active = null;
      await _save();
    } else if (p.state == FocusState.improved &&
        f.status != FocusStatus.improved) {
      f.status = FocusStatus.improved;
      await _save();
    }
    return p;
  }

  void _load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      active = j['active'] == null
          ? null
          : Focus.fromJson(j['active'] as Map<String, dynamic>);
      history.addAll([
        for (final h in j['history'] as List)
          Focus.fromJson(h as Map<String, dynamic>),
      ]);
    } on Object catch (e) {
      // Keep the unreadable file aside instead of overwriting it.
      debugPrint('Ply: could not read ${file.path}: $e');
      file.renameSync('${file.path}.bad');
      active = null;
      history.clear();
    }
  }

  Future<void> _writing = Future.value();

  Future<void> _save() {
    notifyListeners();
    final file = _file;
    if (file == null) return Future.value();
    final text = jsonEncode({
      'version': 1,
      'active': active?.toJson(),
      'history': [for (final f in history) f.toJson()],
    });
    return _writing = _writing.then((_) async {
      try {
        await Directory(file.parent.path).create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(file.path);
      } on Object catch (e) {
        debugPrint('Ply: could not save focus: $e');
      }
    });
  }
}
