import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../theme/custom_board.dart';
import 'import_problem.dart';
import 'piece_set_import.dart';

/// The player's own board themes and piece sets, in the data folder:
/// `boards/<id>.json` and `pieces/<id>/wK.svg` and so on.
class CustomLooks extends ChangeNotifier {
  CustomLooks(Directory dir)
    : _boards = Directory('${dir.path}/boards'),
      _pieces = Directory('${dir.path}/pieces');

  final Directory _boards, _pieces;

  List<CustomBoard> boards = [];
  List<PieceSet> pieceSets = [];

  CustomBoard? board(String? id) => boards.where((b) => b.id == id).firstOrNull;
  PieceSet? pieceSet(String? id) =>
      pieceSets.where((s) => s.id == id).firstOrNull;

  /// Reads what is there. A theme that can't be read is left out, and so is a
  /// piece whose file is lost or broken; the files stay as they are.
  Future<void> load() async {
    boards = [
      for (final e in await _list(_boards))
        if (e is File && _name(e).toLowerCase().endsWith('.json'))
          ?await _readBoard(e),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    pieceSets = [
      for (final e in await _list(_pieces))
        if (e is Directory && !_name(e).endsWith(_part)) ?await _readSet(e),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  static const _part = '.kiv-part';

  Future<List<FileSystemEntity>> _list(Directory d) async {
    try {
      return await d.exists() ? await d.list(followLinks: false).toList() : [];
    } on FileSystemException catch (e) {
      debugPrint('kiv: could not read ${d.path}: $e');
      return [];
    }
  }

  static String _name(FileSystemEntity e) =>
      e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);

  Future<CustomBoard?> _readBoard(File f) async {
    try {
      final name = _name(f);
      return CustomBoard.parse(
        await f.readAsBytes(),
        id: name.substring(0, name.length - 5),
      );
    } catch (e) {
      debugPrint('kiv: skipped the board theme ${f.path}: $e');
      return null;
    }
  }

  Future<PieceSet?> _readSet(Directory d) async {
    final art = <String, PieceArt>{};
    for (final e in await _list(d)) {
      final piece = e is File ? pieceOfFile(_name(e)) : null;
      if (piece == null) continue;
      try {
        if (await (e as File).length() > maxPieceBytes) continue;
        final a = PieceArt(await e.readAsBytes(), piece.$2);
        if (await canDraw(a)) art[piece.$1] = a;
      } on FileSystemException {
        continue;
      }
    }
    final id = _name(d);
    return art.isEmpty ? null : PieceSet(id: id, name: id, art: art);
  }

  /// Saves a theme and returns it with its id.
  Future<CustomBoard> addBoard(CustomBoard b) => _saving(() async {
    await _boards.create(recursive: true);
    final id = await _freeId(
      b.name,
      'My board',
      (id) => File('${_boards.path}/$id.json').exists(),
    );
    final saved = b.copyWith(id: id);
    final tmp = File('${_boards.path}/$id.json.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(saved.toJson()),
      flush: true,
    );
    await tmp.rename('${_boards.path}/$id.json');
    boards = [...boards, saved];
    return saved;
  });

  /// Saves a set, all of it or nothing, and returns it with its id.
  Future<PieceSet> addPieceSet(PieceSet s) => _saving(() async {
    final id = await _freeId(
      s.name,
      'My pieces',
      (id) => Directory('${_pieces.path}/$id').exists(),
    );
    final part = Directory('${_pieces.path}/$id$_part');
    if (await part.exists()) await part.delete(recursive: true);
    await part.create(recursive: true);
    for (final e in s.art.entries) {
      await File('${part.path}/${e.key}.${e.value.format}')
          .writeAsBytes(e.value.bytes, flush: true);
    }
    await part.rename('${_pieces.path}/$id');
    // The folder is all that keeps the name, so the set is called like it.
    final saved = PieceSet(id: id, name: id, art: s.art);
    pieceSets = [...pieceSets, saved];
    return saved;
  });

  Future<void> deleteBoard(CustomBoard b) => _saving(() async {
    if (board(b.id) == null) return;
    final f = File('${_boards.path}/${b.id}.json');
    if (await f.exists()) await f.delete();
    boards = [
      for (final x in boards)
        if (x.id != b.id) x,
    ];
  });

  Future<void> deletePieceSet(PieceSet s) => _saving(() async {
    if (pieceSet(s.id) == null) return;
    final d = Directory('${_pieces.path}/${s.id}');
    if (await d.exists()) await d.delete(recursive: true);
    pieceSets = [
      for (final x in pieceSets)
        if (x.id != s.id) x,
    ];
  });

  Future<T> _saving<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on FileSystemException {
      throw const ImportProblem('kiv could not change its data folder.');
    } finally {
      notifyListeners();
    }
  }

  /// A file name made of [name], with a number behind it when taken.
  static Future<String> _freeId(
    String name,
    String fallback,
    Future<bool> Function(String id) taken,
  ) async {
    final base = safeFileName(name, fallback);
    var id = base;
    for (var n = 2; await taken(id); n++) {
      id = '$base $n';
    }
    return id;
  }
}

/// [name] without what Windows does not allow in a file name.
String safeFileName(String name, String fallback) {
  final s = cleanName(name.replaceAll(RegExp(r'[<>:"/\\|?*]'), ' '))
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  final reserved = RegExp(
    r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$',
    caseSensitive: false,
  );
  return s.isEmpty || reserved.hasMatch(s) ? fallback : s;
}
