import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/storage/settings.dart';

void main() {
  test(
    '"Demonstrate why wrong moves fail" is on by default and persists',
    () async {
      final dir = Directory.systemTemp.createTempSync('ply_demo_setting');
      addTearDown(() => dir.deleteSync(recursive: true));
      final a = Settings(dir);
      await a.load();
      expect(a.demonstrateWrong, isTrue);
      await a.update((x) => x.demonstrateWrong = false);
      final b = Settings(dir);
      await b.load();
      expect(b.demonstrateWrong, isFalse);
    },
  );
}
