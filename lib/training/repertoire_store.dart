import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';

import '../online/study_import.dart' show ImportedPgn;
import '../storage/game_store.dart' show newId;
import 'repertoire.dart';

/// How well one position is known.
class PositionProgress {
  PositionProgress({
    required this.box,
    required this.streak,
    required this.due,
  });

  /// The step of the schedule: 0 after a miss.
  int box;

  /// Right answers in a row.
  int streak;
  DateTime due;

  bool get mastered => box >= RepertoireStore.masteredBox;
}

/// One imported study or PGN file.
class SavedRepertoire {
  SavedRepertoire({
    required this.id,
    required this.name,
    required this.source,
    required this.pgn,
    required this.addedAt,
    Map<String, Side>? sides,
  }) : sides = sides ?? {};

  final String id;
  String name;

  /// The link it came from, or empty for PGN text and files.
  final String source;
  String pgn;
  final DateTime addedAt;

  /// The sides the player chose, by chapter name.
  final Map<String, Side> sides;

  List<RepertoireChapter>? _chapters;

  /// Read from the PGN when first needed; empty if it cannot be read.
  List<RepertoireChapter> get chapters {
    try {
      return _chapters ??= parseRepertoire(pgn).chapters;
    } on FormatException {
      return _chapters = const [];
    }
  }

  /// The side to train a chapter as: the player's choice, else what the PGN
  /// says, else what its other chapters say, else White.
  Side sideOf(RepertoireChapter c) =>
      sides[c.name] ??
      c.detected ??
      chapters.map((x) => x.detected).nonNulls.firstOrNull ??
      Side.white;
}

/// How far the positions of some chapters are.
class RepertoireStatus {
  int total = 0, fresh = 0, due = 0, learning = 0, mastered = 0;

  /// Positions to practise now: due again, or never seen.
  int get open => due + fresh;
}

/// The player's repertoires and what they know of them, kept in
/// `repertoires.json`. With no folder it only lives in memory (tests).
class RepertoireStore extends ChangeNotifier {
  RepertoireStore([this.dir, DateTime Function()? clock])
    : _now = clock ?? DateTime.now;

  static const schemaVersion = 1;
  static const _days = [1, 3, 7, 21, 60];

  /// From here a position only comes back after weeks.
  static const masteredBox = 4;

  final Directory? dir;
  final DateTime Function() _now;
  final _items = <SavedRepertoire>[];

  /// Progress by side, position and move, shared by every chapter, study and
  /// import that asks for the same move in the same position.
  final _progress = <String, PositionProgress>{};
  String? loadError;

  List<SavedRepertoire> get items => List.unmodifiable(_items);

  File? get _file => dir == null ? null : File('${dir!.path}/repertoires.json');

  static String _id(Side side, String key, String uci) =>
      '${side.name} $key $uci';

  /// What is known of a position: any of its moves counts. Null when it was
  /// never answered.
  PositionProgress? progressOf(Side side, String key, Iterable<String> ucis) {
    PositionProgress? best;
    for (final uci in ucis) {
      final p = _progress[_id(side, key, uci)];
      if (p != null && (best == null || p.box > best.box)) best = p;
    }
    return best;
  }

  bool isDue(PositionProgress p) => !p.due.isAfter(_now());

  /// Records an answer for a position with the accepted moves [ucis], the
  /// recommended one first. [held] keeps its place in the schedule: the
  /// player found a sound move of their own and was then told the study's.
  Future<void> record(
    Side side,
    String key,
    List<String> ucis, {
    required bool right,
    bool held = false,
  }) {
    final now = _now();
    final p =
        progressOf(side, key, ucis) ??
        (_progress[_id(side, key, ucis.first)] = PositionProgress(
          box: 0,
          streak: 0,
          due: now,
        ));
    if (!right) {
      p
        ..box = 0
        ..streak = 0
        ..due = now;
    } else if (held) {
      p.due = now.add(Duration(days: _days[math.max(0, p.box - 1)]));
    } else {
      p
        ..due = now.add(Duration(days: _days[math.min(p.box, 4)]))
        ..box = math.min(p.box + 1, _days.length)
        ..streak += 1;
    }
    notifyListeners();
    return _save();
  }

  /// The status of [chapters], each position counted once.
  RepertoireStatus statusOf(Iterable<(RepertoireChapter, Side)> chapters) {
    final moves = <(Side, String), Set<String>>{};
    for (final (c, side) in chapters) {
      for (final n in c.nodes(side)) {
        if (n.position.turn != side) continue;
        final ok = n.movesFor(side);
        if (ok.isEmpty) continue;
        (moves[(side, n.key)] ??= {}).addAll(ok.map((m) => m.uci!));
      }
    }
    final s = RepertoireStatus()..total = moves.length;
    for (final MapEntry(key: (side, key), value: ucis) in moves.entries) {
      final p = progressOf(side, key, ucis);
      if (p == null) {
        s.fresh++;
        continue;
      }
      if (isDue(p)) s.due++;
      p.mastered ? s.mastered++ : s.learning++;
    }
    return s;
  }

  RepertoireStatus status(SavedRepertoire r) =>
      statusOf([for (final c in r.chapters) (c, r.sideOf(c))]);

  /// Positions due again in all repertoires (not the ones never seen).
  int get dueCount => statusOf([
    for (final r in _items)
      for (final c in r.chapters) (c, r.sideOf(c)),
  ]).due;

  /// Keeps [p]. The same link again replaces the moves and keeps the progress
  /// and the chosen sides; the same PGN again changes nothing. Two files that
  /// only share a name are two repertoires.
  Future<SavedRepertoire> add(ImportedPgn p) async {
    var r = _items
        .where((x) => p.source.isEmpty ? x.pgn == p.pgn : x.source == p.source)
        .firstOrNull;
    if (r != null) {
      r
        ..pgn = p.pgn
        ..name = p.name
        .._chapters = null;
    } else {
      r = SavedRepertoire(
        id: newId(),
        name: p.name,
        source: p.source,
        pgn: p.pgn,
        addedAt: _now(),
      );
      _items.insert(0, r);
    }
    notifyListeners();
    await _save();
    return r;
  }

  Future<void> setSide(SavedRepertoire r, RepertoireChapter c, Side side) {
    r.sides[c.name] = side;
    notifyListeners();
    return _save();
  }

  /// Takes [r] off the list. What was learned is kept, in case it (or another
  /// study with the same moves) is imported again.
  Future<void> remove(SavedRepertoire r) {
    _items.remove(r);
    notifyListeners();
    return _save();
  }

  Future<void> load() async {
    final file = _file;
    if (file == null || !await file.exists()) return;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if ((j['version'] as int? ?? 1) > schemaVersion) {
        throw const FormatException('from a newer Ply');
      }
      final items = [
        for (final e in j['items'] as List)
          SavedRepertoire(
            id: e['id'] as String,
            name: e['name'] as String,
            source: e['source'] as String,
            pgn: e['pgn'] as String,
            addedAt: DateTime.parse(e['added'] as String),
            sides: {
              for (final s in (e['sides'] as Map).entries)
                s.key as String: Side.values.byName(s.value as String),
            },
          ),
      ];
      final progress = {
        for (final e in (j['progress'] as Map).entries)
          e.key as String: PositionProgress(
            box: e.value['b'] as int,
            streak: e.value['s'] as int,
            due: DateTime.parse(e.value['d'] as String),
          ),
      };
      _items
        ..clear()
        ..addAll(items);
      _progress
        ..clear()
        ..addAll(progress);
    } catch (e) {
      // Keep the unreadable file instead of overwriting it on the next save.
      final backup =
          '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}';
      await file.rename(backup);
      loadError =
          'Your repertoires could not be read and were moved to $backup';
    }
    notifyListeners();
  }

  Future<void> _queue = Future.value();

  /// Saves run one at a time; each writes the state as it is when it runs.
  Future<void> _save() => _queue = _queue.then((_) async {
    try {
      await _write();
    } on Object catch (e) {
      debugPrint('Ply: could not save repertoires: $e');
    }
  });

  Future<void> _write() async {
    final file = _file;
    if (file == null) return;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': schemaVersion,
        'items': [
          for (final r in _items)
            {
              'id': r.id,
              'name': r.name,
              'source': r.source,
              'pgn': r.pgn,
              'added': r.addedAt.toIso8601String(),
              'sides': {for (final e in r.sides.entries) e.key: e.value.name},
            },
        ],
        'progress': {
          for (final e in _progress.entries)
            e.key: {
              'b': e.value.box,
              's': e.value.streak,
              'd': e.value.due.toIso8601String(),
            },
        },
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }
}
