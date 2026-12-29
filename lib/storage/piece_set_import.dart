import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/custom_board.dart' show cleanName;
import 'import_problem.dart';

/// Largest image of one piece, and largest zip or set.
const maxPieceBytes = 2 * 1024 * 1024;
const maxPieceSetBytes = 20 * 1024 * 1024;

/// Largest side of a PNG or WebP piece, in pixels.
const maxPiecePixels = 4096;

/// The twelve pieces, by the names their files have.
const pieceCodes = [
  'wK', 'wQ', 'wR', 'wB', 'wN', 'wP', //
  'bK', 'bQ', 'bR', 'bB', 'bN', 'bP',
];

/// Where a piece comes in several formats, the first of these is used.
const _formats = ['svg', 'png', 'webp'];

final _pieceFile = RegExp(
  r'^([wb])([kqrbnp])\.(svg|png|webp)$',
  caseSensitive: false,
);

/// The image of one piece.
class PieceArt {
  const PieceArt(this.bytes, this.format);
  final Uint8List bytes;

  /// svg, png or webp.
  final String format;
  bool get isSvg => format == 'svg';
}

/// A piece set of the player's own.
class PieceSet {
  const PieceSet({this.id = '', required this.name, required this.art});

  /// Its folder's name; empty while not saved.
  final String id;
  final String name;

  /// By code, such as wK. A saved set may lack some that were lost since;
  /// those are drawn with the built-in pieces.
  final Map<String, PieceArt> art;

  /// Styles inside an SVG are not drawn, so its colours may be off.
  bool get mayLookDifferent => art.values.any(
    (a) => a.isSvg && String.fromCharCodes(a.bytes).contains('<style'),
  );
}

/// The code and format of a piece's file name, or null for other files.
(String, String)? pieceOfFile(String name) {
  final m = _pieceFile.firstMatch(name);
  if (m == null) return null;
  return ('${m[1]!.toLowerCase()}${m[2]!.toUpperCase()}', m[3]!.toLowerCase());
}

/// One candidate file: its size as far as known, and how to read it.
typedef _Entry = ({String code, String format, Uint8List Function() read});

/// Reads the set in [folder] itself or in one folder inside it.
Future<PieceSet> readPieceFolder(Directory folder) async {
  final groups = <String, List<_Entry>>{};
  Future<void> look(Directory d) async {
    await for (final e in d.list(followLinks: false)) {
      if (e is! File) continue;
      final piece = pieceOfFile(e.uri.pathSegments.last);
      if (piece == null) continue;
      (groups[d.path] ??= []).add((
        code: piece.$1,
        format: piece.$2,
        read: () => e.lengthSync() > maxPieceBytes
            ? throw _TooLarge()
            : e.readAsBytesSync(),
      ));
    }
  }

  try {
    await look(folder);
    if (groups.isEmpty) {
      await for (final e in folder.list(followLinks: false)) {
        if (e is Directory) {
          try {
            await look(e);
          } on FileSystemException {
            continue; // not ours to read, so not the set either
          }
        }
      }
    }
    final name = folder.uri.pathSegments.lastWhere(
      (s) => s.isNotEmpty,
      orElse: () => '',
    );
    return await _build(name, groups);
  } on FileSystemException {
    throw const ImportProblem('This folder can\'t be read.');
  }
}

/// Reads the set in a zip, whose file is called [fileName].
Future<PieceSet> readPieceZip(Uint8List bytes, String fileName) async {
  if (bytes.length > maxPieceSetBytes) {
    throw const ImportProblem('This zip is too large (over 20 MB).');
  }
  // Away from the screen's thread: unzipping can take a moment.
  final art = await Isolate.run(() => _unzip(bytes));
  return _checked(
    fileName.replaceFirst(RegExp(r'\.zip$', caseSensitive: false), ''),
    art,
  );
}

Map<String, PieceArt> _unzip(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const ImportProblem('This is not a zip file that kiv can open.');
  }
  if (archive.isEmpty) {
    throw const ImportProblem('This is not a zip file that kiv can open.');
  }
  final groups = <String, List<_Entry>>{};
  for (final f in archive) {
    final path = f.name.replaceAll('\\', '/');
    // Nothing is ever written to a path from the zip, but one that points
    // outside its folder was made to do harm.
    if (path.startsWith('/') ||
        path.contains(':') ||
        path.split('/').contains('..')) {
      throw const ImportProblem(
        'This zip has unsafe file paths, so it was not opened.',
      );
    }
    if (!f.isFile || f.isSymbolicLink) continue;
    final cut = path.lastIndexOf('/');
    final piece = pieceOfFile(path.substring(cut + 1));
    if (piece == null) continue;
    (groups[path.substring(0, cut + 1)] ??= []).add((
      code: piece.$1,
      format: piece.$2,
      read: () {
        // The size a zip states can be false, so it is counted as well.
        if (f.size > maxPieceBytes) throw _TooLarge();
        final out = _Capped();
        try {
          f.writeContent(out);
        } catch (_) {
          if (!out.full) rethrow;
        }
        if (out.full) throw _TooLarge();
        return Uint8List.fromList(out.getBytes());
      },
    ));
  }
  return _pick(groups);
}

/// Memory that takes no more than a piece may have.
class _Capped extends OutputMemoryStream {
  bool full = false;

  void _room(int more) {
    if (length + more <= maxPieceBytes) return;
    full = true;
    throw _TooLarge();
  }

  @override
  void reserve(int total) {
    if (total <= maxPieceBytes) super.reserve(total);
  }

  @override
  void writeByte(int value) {
    _room(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _room(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _room(stream.length);
    super.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _room(count);
    super.writeBackReference(distance, count);
  }
}

class _TooLarge implements Exception {}

Future<PieceSet> _build(String name, Map<String, List<_Entry>> groups) =>
    _checked(name, _pick(groups));

/// Reads the pieces of the folder that has the most of them.
Map<String, PieceArt> _pick(Map<String, List<_Entry>> groups) {
  if (groups.isEmpty) {
    throw const ImportProblem(
      'No chess pieces found. The files must be called wK, wQ, wR, wB, wN, wP '
      'and bK, bQ, bR, bB, bN, bP, as .svg, .png or .webp.',
    );
  }
  int count(List<_Entry> g) => {for (final e in g) e.code}.length;
  final best = groups.values.reduce((a, b) => count(b) > count(a) ? b : a);
  final missing = [
    for (final c in pieceCodes)
      if (!best.any((e) => e.code == c)) c,
  ];
  if (missing.isNotEmpty) {
    throw ImportProblem(
      'This set is not complete. Missing: ${missing.join(', ')}.',
    );
  }
  final art = <String, PieceArt>{}, large = <String>[], broken = <String>[];
  var total = 0;
  for (final c in pieceCodes) {
    final e =
        ([
              for (final e in best)
                if (e.code == c) e,
            ]..sort(
              (a, b) => _formats
                  .indexOf(a.format)
                  .compareTo(_formats.indexOf(b.format)),
            ))
            .first;
    try {
      final bytes = e.read();
      total += bytes.length;
      art[c] = PieceArt(bytes, e.format);
    } on _TooLarge {
      large.add(c);
    } catch (_) {
      broken.add(c);
    }
    if (total > maxPieceSetBytes) {
      throw const ImportProblem('This set is too large (over 20 MB).');
    }
  }
  if (large.isNotEmpty) {
    throw ImportProblem('Over 2 MB each: ${large.join(', ')}.');
  }
  if (broken.isNotEmpty) throw _unreadable(broken);
  return art;
}

ImportProblem _unreadable(List<String> codes) => ImportProblem(
  'These pieces are not images that kiv can show: ${codes.join(', ')}.',
);

/// The set, once every image has been drawn as a test.
Future<PieceSet> _checked(String name, Map<String, PieceArt> art) async {
  final broken = [
    for (final e in art.entries)
      if (!await canDraw(e.value)) e.key,
  ];
  if (broken.isNotEmpty) throw _unreadable(broken);
  final clean = cleanName(name);
  return PieceSet(name: clean.isEmpty ? 'My pieces' : clean, art: art);
}

/// Whether the image loads and has a sensible size.
Future<bool> canDraw(PieceArt a) async {
  try {
    if (a.isSvg) {
      final info = await vg.loadPicture(SvgBytesLoader(a.bytes), null);
      final ok = !info.size.isEmpty && info.size.isFinite;
      info.picture.dispose();
      return ok;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(a.bytes);
    final image = await ui.ImageDescriptor.encoded(buffer);
    try {
      // Before it is unpacked: a small file can hold a huge picture.
      if (image.width > maxPiecePixels || image.height > maxPiecePixels) {
        return false;
      }
      final codec = await image.instantiateCodec(targetWidth: 32);
      (await codec.getNextFrame()).image.dispose();
      codec.dispose();
      return true;
    } finally {
      image.dispose();
      buffer.dispose();
    }
  } catch (_) {
    return false;
  }
}
