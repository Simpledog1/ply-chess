import 'dart:convert';

import 'package:flutter/material.dart' show Color;

import '../storage/import_problem.dart';
import 'ply_theme.dart';

/// Largest board theme file that is read.
const maxBoardThemeBytes = 64 * 1024;

/// A board theme of the player's own. Its file is the one that is imported:
///
///     {"name": "Sea", "lightSquare": "#DCE9F2", "darkSquare": "#4F7FA3",
///      "lastMoveHighlight": "#F2D16B80", "selectedSquare": "#3366CC80",
///      "checkHighlight": "#E53935"}
///
/// Colours are #RGB, #RRGGBB or #RRGGBBAA; the three highlights are optional.
class CustomBoard {
  const CustomBoard({
    this.id = '',
    required this.name,
    required this.light,
    required this.dark,
    this.lastMove,
    this.selected,
    this.check,
  });

  /// Its file's name, without the extension; empty while not saved.
  final String id;
  final String name;
  final Color light, dark;

  /// Null keeps kiv's own highlight.
  final Color? lastMove, selected, check;

  BoardTheme get theme => BoardTheme(
    light,
    dark,
    lastMove: lastMove ?? BoardColors.lastMove,
    selected: selected ?? BoardColors.selected,
    check: check ?? BoardColors.check,
  );

  CustomBoard copyWith({String? id, String? name}) => CustomBoard(
    id: id ?? this.id,
    name: name ?? this.name,
    light: light,
    dark: dark,
    lastMove: lastMove,
    selected: selected,
    check: check,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'lightSquare': hexOf(light),
    'darkSquare': hexOf(dark),
    if (lastMove case final c?) 'lastMoveHighlight': hexOf(c),
    if (selected case final c?) 'selectedSquare': hexOf(c),
    if (check case final c?) 'checkHighlight': hexOf(c),
  };

  /// Reads a theme file, or throws an [ImportProblem] that names everything
  /// wrong with it.
  static CustomBoard parse(List<int> bytes, {String id = ''}) {
    if (bytes.length > maxBoardThemeBytes) {
      throw const ImportProblem('This file is too large for a board theme.');
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes).replaceFirst('\uFEFF', ''));
    } on FormatException {
      throw const ImportProblem('This file is not valid JSON.');
    }
    if (json is! Map<String, dynamic>) {
      throw const ImportProblem('This file does not hold a board theme.');
    }
    final j = json;
    final wrong = <String>[];
    Color? color(String key, {bool required = false, int alpha = 0xFF}) {
      final v = j[key];
      if (v == null) {
        if (required) wrong.add('"$key" is missing');
        return null;
      }
      final c = v is String ? parseHexColor(v, alpha: alpha) : null;
      if (c == null) wrong.add('"$key" is not a colour like #4F7FA3');
      return c;
    }

    final name = switch (j['name']) {
      final String s => cleanName(s),
      _ => '',
    };
    if (name.isEmpty) wrong.add('"name" is missing');
    final light = color('lightSquare', required: true);
    final dark = color('darkSquare', required: true);
    final lastMove = color('lastMoveHighlight', alpha: 0x66);
    final selected = color('selectedSquare', alpha: 0x80);
    final check = color('checkHighlight');
    if (wrong.isNotEmpty) {
      throw ImportProblem('This theme can\'t be used: ${wrong.join('; ')}.');
    }
    return CustomBoard(
      id: id,
      name: name,
      // Squares are never see-through.
      light: light!.withValues(alpha: 1),
      dark: dark!.withValues(alpha: 1),
      lastMove: lastMove,
      selected: selected,
      check: check,
    );
  }
}

/// #RGB, #RRGGBB or #RRGGBBAA, with or without the #; null for anything else.
/// Without its own opacity the colour gets [alpha], so that a highlight given
/// as a plain colour lets the square show through.
Color? parseHexColor(String text, {int alpha = 0xFF}) {
  var h = text.trim();
  if (h.startsWith('#')) h = h.substring(1);
  if (!RegExp(r'^([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$')
      .hasMatch(h)) {
    return null;
  }
  if (h.length == 3) h = [for (final c in h.split('')) '$c$c'].join();
  final rgb = int.parse(h.substring(0, 6), radix: 16);
  final a = h.length == 8 ? int.parse(h.substring(6), radix: 16) : alpha;
  return Color(a << 24 | rgb);
}

/// #RRGGBB, with the opacity behind it when not solid.
String hexOf(Color c) {
  final v = c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
  final alpha = v.substring(0, 2);
  return '#${v.substring(2)}${alpha == 'FF' ? '' : alpha}';
}

/// A name on one line and of a length that fits its card.
String cleanName(String s) {
  final one = s.replaceAll(RegExp(r'[\s\x00-\x1F\x7F]+'), ' ').trim();
  return one.length <= 40 ? one : one.substring(0, 40).trim();
}
