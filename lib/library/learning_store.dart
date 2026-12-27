import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Which lesson practice positions the player has solved, kept in
/// `learning.json` next to the other local data. With no folder it only lives
/// in memory (tests).
class LearningStore extends ChangeNotifier {
  LearningStore([this.dir]);

  static const schemaVersion = 1;
  final Directory? dir;
  final _solved = <String, DateTime>{};

  /// Set when the file could not be read; it was moved aside, not erased.
  String? loadError;

  File? get _file => dir == null
      ? null
      : File('${dir!.path}${Platform.pathSeparator}learning.json');

  /// Ids of the puzzles solved in lessons.
  Set<String> get solvedIds => _solved.keys.toSet();

  bool solved(String puzzleId) => _solved.containsKey(puzzleId);

  /// When [puzzleId] was first solved, or null.
  DateTime? solvedAt(String puzzleId) => _solved[puzzleId];

  Future<void> load() async {
    final file = _file;
    if (file == null || !await file.exists()) return;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final v = j['version'] as int? ?? 1;
      if (v > schemaVersion) {
        throw FormatException('Learning progress is from a newer Ply (v$v)');
      }
      final loaded = <String, DateTime>{
        for (final e in (j['solved'] as Map<String, dynamic>).entries)
          e.key: DateTime.parse(e.value as String),
      };
      _solved
        ..clear()
        ..addAll(loaded);
    } catch (e) {
      // Keep the unreadable file instead of overwriting it on the next save.
      final backup =
          '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}';
      _solved.clear();
      try {
        await file.rename(backup);
        loadError =
            'Lesson progress could not be read and was moved to $backup';
      } on FileSystemException catch (e) {
        loadError = 'Lesson progress could not be read ($e)';
      }
    }
    notifyListeners();
  }

  /// Records a solved position; one already recorded is left as it is.
  Future<void> markSolved(String puzzleId, {DateTime? at}) async {
    if (_solved.containsKey(puzzleId)) return;
    _solved[puzzleId] = at ?? DateTime.now();
    notifyListeners();
    await _save();
  }

  /// Adds progress saved by an older Ply in `settings.json`. Ids already here
  /// keep their time; nothing is written when nothing is new.
  Future<void> importLegacy(Iterable<String> ids) async {
    final now = DateTime.now();
    var added = false;
    for (final id in ids) {
      if (_solved.containsKey(id)) continue;
      _solved[id] = now;
      added = true;
    }
    if (!added) return;
    notifyListeners();
    await _save();
  }

  Future<void> _queue = Future.value();

  /// Saves run one at a time; each writes the state as it is when it runs.
  ///
  /// A save that fails (a locked or read-only folder) must not stop Ply: the
  /// progress stays in memory and [loadError] says what happened.
  Future<void> _save() {
    final next = _queue.then((_) => _write()).catchError((Object e) {
      loadError = 'Lesson progress could not be saved: $e';
    });
    _queue = next;
    return next;
  }

  Future<void> _write() async {
    final file = _file;
    if (file == null) return;
    await dir!.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': schemaVersion,
        'solved': {
          for (final e in _solved.entries) e.key: e.value.toIso8601String(),
        },
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }
}
