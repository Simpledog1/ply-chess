import 'blunder_store.dart';
import 'remediation.dart';

/// The positions of a habit, sorted by what is worth practising now. It only
/// reads the record shared with Your blunders; how often the habit happens in
/// games is measured elsewhere.
class HabitDeck {
  HabitDeck._(
    this.retry,
    this.fresh,
    this.review,
    this.resting,
    this.known,
    this.next,
  );

  /// Missed last time, never tried, and due again after a rest.
  final List<HabitPosition> retry, fresh, review;

  /// Solved and not due yet, the least recently practised first.
  final List<HabitPosition> resting;

  /// How many are learned, or set aside with "I know this".
  final int known;

  /// When the first resting one comes back.
  final DateTime? next;

  /// Sorts [positions] (kept in their order where nothing else decides). The
  /// same position from two games counts once.
  factory HabitDeck.of(
    Iterable<HabitPosition> positions,
    BlunderStore? store, {
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final seen = <String>{};
    final fresh = <HabitPosition>[];
    final retry = <(Blunder, HabitPosition)>[];
    final review = <(Blunder, HabitPosition)>[];
    final resting = <(Blunder, HabitPosition)>[];
    var known = 0;
    for (final p in positions) {
      // A game's first move can't be kept, so it would never leave the deck.
      if (p.prevFen == null || !seen.add(p.fen)) continue;
      final b = store?.byId(p.blunderId);
      if (b == null) {
        fresh.add(p);
      } else if (b.retired) {
        known++;
      } else if (b.triedAt == null) {
        fresh.add(p);
      } else if (b.due.isAfter(at)) {
        resting.add((b, p));
      } else {
        (b.missed ? retry : review).add((b, p));
      }
    }
    int byDue((Blunder, HabitPosition) x, (Blunder, HabitPosition) y) =>
        x.$1.due.compareTo(y.$1.due);
    int byTried((Blunder, HabitPosition) x, (Blunder, HabitPosition) y) {
      final d = x.$1.triedAt!.compareTo(y.$1.triedAt!);
      return d != 0 ? d : byDue(x, y);
    }

    List<HabitPosition> sorted(
      List<(Blunder, HabitPosition)> l,
      int Function((Blunder, HabitPosition), (Blunder, HabitPosition)) by,
    ) => [for (final (_, p) in l..sort(by)) p];

    final next = resting.isEmpty
        ? null
        : resting.map((r) => r.$1.due).reduce((a, b) => a.isBefore(b) ? a : b);
    return HabitDeck._(
      // The one missed longest ago first, so that several take turns.
      sorted(retry, byTried),
      fresh,
      sorted(review, byDue),
      sorted(resting, byTried),
      known,
      next,
    );
  }

  /// Whether the habit has no positions at all.
  bool get isEmpty => ready == 0 && resting.isEmpty && known == 0;

  int get ready => retry.length + fresh.length + review.length;

  /// Up to [n] positions for one drill: missed ones, then new ones, then
  /// those due again. With none of these it is extra practice, which goes
  /// round all the resting ones.
  List<HabitPosition> pick(int n) => [
    ...(ready == 0 ? resting : retry.followedBy(fresh).followedBy(review)).take(
      n,
    ),
  ];
}
