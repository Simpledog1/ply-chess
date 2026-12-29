import 'dart:io';

import 'package:flutter/foundation.dart';

/// Brings the data of Ply, kiv's earlier name, along. Windows names the data
/// folder after the app, so kiv's own folder starts empty: the first start
/// copies the `Ply` folder beside it, which stays as it was. Returns the
/// folder to use, which is the old one while a copy does not succeed, so the
/// player never finds their games gone.
Future<Directory> carryOverData(Directory dir) async {
  final old = Directory('${dir.parent.path}${Platform.pathSeparator}Ply');
  final part = Directory('${dir.path}.part');
  try {
    if (await dir.exists() && !await dir.list().isEmpty) return dir;
    if (!await old.exists() || await old.list().isEmpty) return dir;
    // A copy that was cut short starts again.
    if (await part.exists()) await part.delete(recursive: true);
    await _copy(old, part);
    // Only a complete copy takes the place of the empty folder.
    if (await dir.exists()) await dir.delete();
    await part.rename(dir.path);
    return dir;
  } on FileSystemException catch (e) {
    debugPrint('kiv: could not copy the data of Ply: $e');
    return old;
  }
}

Future<void> _copy(Directory from, Directory to) async {
  await to.create(recursive: true);
  await for (final e in from.list(followLinks: false)) {
    final path =
        '${to.path}${Platform.pathSeparator}'
        '${e.uri.pathSegments.lastWhere((s) => s.isNotEmpty)}';
    if (e is Directory) await _copy(e, Directory(path));
    if (e is File) await e.copy(path);
  }
}
