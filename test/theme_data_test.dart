// Theme data: every theme a weakness maps to exists in the bundled pack, and
// the motif names and priority cover the themes the app teaches.
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/weakness_themes.dart';

import 'training_test.dart' show pack;

void main() {
  test('every theme a weakness maps to exists in the bundled pack', () {
    final seen = {for (final p in pack) ...p.themes};
    for (final title in weaknessTitles) {
      for (final t in themesForWeakness(title)) {
        expect(seen, contains(t), reason: '$title -> $t');
      }
    }
  });

  test('discovered check is a named motif', () {
    expect(themeName('discoveredCheck'), 'Discovered check');
    expect(
      primaryThemeOf(['middlegame', 'discoveredCheck', 'short']),
      'discoveredCheck',
    );
    expect(
      primaryThemeOf(['discoveredCheck', 'discoveredAttack']),
      'discoveredAttack',
    );
    expect(themesForWeakness('Tactics'), contains('discoveredCheck'));
  });
}
