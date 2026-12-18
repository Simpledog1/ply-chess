import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/stats.dart';

void main() {
  test('a clearly higher rate is significant, a similar one is not', () {
    // 12 of 40 against 60 of 600 (30% vs 10%).
    expect(higherRatePValue(12, 40, 60, 600), lessThan(0.01));
    expect(clearlyHigher(12, 40, 60, 600), isTrue);
    // 5 of 40 against 60 of 600 (12.5% vs 10%): not clearly higher.
    expect(clearlyHigher(5, 40, 60, 600), isFalse);
    // Higher by ratio but far too few moves to be sure.
    expect(clearlyHigher(1, 3, 10, 100), isFalse);
  });

  test('nothing is claimed without a comparison or without exposure', () {
    expect(higherRatePValue(3, 10, 0, 0), 1);
    expect(clearlyHigher(0, 0, 5, 50), isFalse);
    expect(clearlyHigher(3, 10, 0, 0), isFalse);
    expect(higherRatePValue(0, 10, 0, 10), 1);
  });

  test('clearlyLower mirrors clearlyHigher', () {
    expect(clearlyLower(5, 100, 34, 100), isTrue); // 5% vs 34%
    expect(clearlyLower(30, 100, 34, 100), isFalse);
  });

  test('Wilson interval brackets the rate', () {
    final (lo, hi) = wilson(10, 40);
    expect(lo, lessThan(0.25));
    expect(hi, greaterThan(0.25));
    expect(wilson(0, 0), (0.0, 1.0));
  });
}
