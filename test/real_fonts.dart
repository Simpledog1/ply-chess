import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the fonts the app ships, so widget tests lay text out at its real
/// width instead of the wide placeholder font (which overflows everything).
Future<void> loadRealFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  Future<ByteData> f(String p) async =>
      ByteData.sublistView(await File(p).readAsBytes());
  await (FontLoader('Roboto')
        ..addFont(f('assets/fonts/roboto-regular.ttf'))
        ..addFont(f('assets/fonts/roboto-medium.ttf'))
        ..addFont(f('assets/fonts/roboto-bold.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(
        f('$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf'),
      ))
      .load();
}
