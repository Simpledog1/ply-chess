import 'package:flutter_test/flutter_test.dart';
import 'package:ply/ui/dates.dart';

void main() {
  test('dates read the same everywhere', () {
    expect(shortDate(DateTime(2026, 1, 2)), '2 Jan');
    expect(fullDate(DateTime(2026, 12, 29)), '29 Dec 2026');
    expect(pgnDate('2026.12.09'), '9 Dec 2026');
  });

  test('a PGN date shows only the parts it has', () {
    expect(pgnDate('2026.12.??'), 'Dec 2026');
    expect(pgnDate('2026.??.??'), '2026');
    expect(pgnDate('2026'), '2026');
    expect(pgnDate('????.??.??'), '');
    expect(pgnDate(''), '');
    expect(pgnDate('2026.13.40'), '2026');
  });
}
