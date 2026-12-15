import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';

/// Records what a screen asks for instead of reviewing anything, and lets a
/// test put it in any state.
class SpyReviewer extends BulkReviewer {
  SpyReviewer(GameStore store)
    : super(
        store: store,
        engine: () async => throw StateError('not used'),
        depth: () => 8,
      );

  final calls = <(ChessSite, String, int)>[];
  int stops = 0;

  @override
  Future<void> start(ChessSite site, String username, int games) async {
    calls.add((site, username, games));
  }

  @override
  void stop() => stops++;

  void show(BulkPhase p, {int total = 0, int reviewed = 0, String? note}) {
    phase = p;
    this.total = total;
    this.reviewed = reviewed;
    message = note;
    notifyListeners();
  }
}
