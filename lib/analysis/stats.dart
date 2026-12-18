import 'dart:math' as math;

/// One-sided p-value (Fisher's exact test) that the rate [h1]/[n1] is higher
/// than [h0]/[n0] by chance alone. 1 when the test cannot be made. Exact, so
/// it stays honest with the small counts Insights deals with.
double higherRatePValue(int h1, int n1, int h0, int n0) {
  if (n1 <= 0 || n0 <= 0) return 1;
  final n = n1 + n0, k = h1 + h0;
  if (k == 0 || k == n) return 1;
  final lf = List<double>.filled(n + 1, 0);
  for (var i = 1; i <= n; i++) {
    lf[i] = lf[i - 1] + math.log(i);
  }
  double lc(int a, int b) => lf[a] - lf[b] - lf[a - b];
  var p = 0.0;
  for (var x = math.max(h1, k - n0); x <= math.min(k, n1); x++) {
    p += math.exp(lc(k, x) + lc(n - k, n1 - x) - lc(n, n1));
  }
  return p.clamp(0.0, 1.0);
}

/// Wilson score interval for [hits] out of [n] (95%), as (low, high).
(double, double) wilson(int hits, int n, {double z = 1.96}) {
  if (n == 0) return (0, 1);
  final p = hits / n;
  final d = 1 + z * z / n;
  final c = (p + z * z / (2 * n)) / d;
  final h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d;
  return (math.max(0, c - h), math.min(1, c + h));
}

/// Whether a rate is clearly higher than a comparison rate: it must be at
/// least [ratio] times as high and unlikely to be chance (p <= [alpha]).
bool clearlyHigher(
  int h1,
  int n1,
  int h0,
  int n0, {
  double ratio = 1.4,
  double alpha = 0.10,
}) {
  if (n1 == 0 || n0 == 0) return false;
  return h1 / n1 >= ratio * (h0 / n0) &&
      higherRatePValue(h1, n1, h0, n0) <= alpha;
}

/// Whether a rate is clearly lower than a comparison rate (mirror of
/// [clearlyHigher]); used to tell whether a habit has improved.
bool clearlyLower(
  int h1,
  int n1,
  int h0,
  int n0, {
  double ratio = 0.6,
  double alpha = 0.10,
}) {
  if (n1 == 0 || n0 == 0) return false;
  return h1 / n1 <= ratio * (h0 / n0) &&
      higherRatePValue(h0, n0, h1, n1) <= alpha;
}
