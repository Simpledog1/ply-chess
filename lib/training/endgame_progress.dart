import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'endgames.dart';

/// A solved drill: [clean] when no hint or take-back was used.
class DrillRecord {
  const DrillRecord({required this.clean, required this.at});
  final bool clean;
  final DateTime at;
}

/// Which endgame drills the player has solved, kept in `endgames.json` next
/// to the other local data. With no folder it only lives in memory (tests).
class EndgameProgress extends ChangeNotifier {
  EndgameProgress([this.dir]);

  static const schemaVersion = 1;
  final Directory? dir;
  final _done = <String, DrillRecord>{};

  /// Set when the file could not be read; it was moved aside, not erased.
  String? loadError;

  File? get _file => dir == null
      ? null
      : File('${dir!.path}${Platform.pathSeparator}endgames.json');

  bool solved(String id) => _done.containsKey(id);
  bool clean(String id) => _done[id]?.clean ?? false;

  /// How many of [drills] are solved, and how many of those cleanly.
  ({int solved, int clean}) tally(Iterable<EndgameDrill> drills) {
    var s = 0, c = 0;
    for (final d in drills) {
      final r = _done[d.id];
      if (r == null) continue;
      s++;
      if (r.clean) c++;
    }
    return (solved: s, clean: c);
  }

  Future<void> load() async {
    final file = _file;
    if (file == null || !await file.exists()) return;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final v = j['version'] as int? ?? 1;
      if (v > schemaVersion) {
        throw FormatException('Endgame progress is from a newer Ply (v$v)');
      }
      _done.clear();
      for (final e in (j['drills'] as Map<String, dynamic>).entries) {
        final r = e.value as Map<String, dynamic>;
        _done[e.key] = DrillRecord(
          clean: r['clean'] as bool,
          at: DateTime.parse(r['at'] as String),
        );
      }
    } catch (e) {
      // Keep the unreadable file instead of overwriting it on the next save.
      final backup =
          '${file.path}.corrupt-${DateTime.now().millisecondsSinceEpoch}';
      await file.rename(backup);
      _done.clear();
      loadError = 'Endgame progress could not be read and was moved to $backup';
    }
    notifyListeners();
  }

  /// Records a solve. A clean solve upgrades an assisted one; nothing ever
  /// downgrades.
  Future<void> record(String id, {required bool clean, DateTime? at}) async {
    final old = _done[id];
    if (old != null && (old.clean || !clean)) return;
    _done[id] = DrillRecord(clean: clean, at: at ?? DateTime.now());
    notifyListeners();
    await _save();
  }

  Future<void> _queue = Future.value();

  /// Saves run one at a time; each writes the state as it is when it runs.
  Future<void> _save() {
    final next = _queue.then((_) => _write());
    _queue = next.catchError((Object _) {});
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
        'drills': {
          for (final e in _done.entries)
            e.key: {'clean': e.value.clean, 'at': e.value.at.toIso8601String()},
        },
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }
}
