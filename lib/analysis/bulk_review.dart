import 'package:flutter/foundation.dart';

import '../chess/chess_game.dart';
import '../engine/uci.dart';
import '../online/online_games.dart';
import '../storage/game_store.dart';
import 'review.dart';
import 'review_runner.dart';

/// Tries per game when its search is interrupted by something else.
const _attempts = 3;

enum BulkPhase { idle, downloading, reviewing, done, stopped, failed }

/// Downloads a player's recent games and reviews each with the engine, one
/// after another, saving every finished review to the [GameStore] so that
/// Insights can use it. Stopping keeps what is finished.
class BulkReviewer extends ChangeNotifier {
  BulkReviewer({
    required this.store,
    required this.engine,
    required this.depth,
    this.busy,
    this.onReviewed,
    this._get,
  });

  final GameStore store;
  final Future<UciEngine> Function() engine;

  /// Review depth, read when each game starts.
  final int Function() depth;

  /// True while something else is using the engine (Analyse screen review).
  final bool Function()? busy;

  /// Called with each game once its finished review is saved.
  final Future<void> Function(SavedGame game)? onReviewed;
  final HttpGet? _get;

  BulkPhase phase = BulkPhase.idle;

  /// Games to review in this run, and how many are finished.
  int total = 0;
  int reviewed = 0;

  /// A short result or error for the screen.
  String? message;

  bool _cancel = false;
  UciEngine? _running;

  bool get running =>
      phase == BulkPhase.downloading || phase == BulkPhase.reviewing;

  /// Downloads up to [games] games of [username] and reviews those that
  /// have no complete review yet.
  Future<void> start(ChessSite site, String username, int games) async {
    if (running) return;
    if (busy?.call() ?? false) {
      _end(BulkPhase.failed, 'Finish the review on the Analyse screen first.');
      return;
    }
    _cancel = false;
    total = 0;
    reviewed = 0;
    message = null;
    phase = BulkPhase.downloading;
    notifyListeners();
    try {
      final feed = GameFeed(
        site,
        username,
        get: _get,
        pageSize: site == ChessSite.lichess ? 100 : 200,
      );
      await feed.validate();
      final pgns = <String>[];
      while (feed.hasMore && pgns.length < games && !_cancel) {
        final page = await feed.nextPgns();
        pgns.addAll(page.take(games - pgns.length));
      }
      if (_cancel) return _end(BulkPhase.stopped, null);
      final batch = await _save(feed, pgns);
      if (batch.isEmpty) {
        return _end(
          BulkPhase.failed,
          'No games found for ${feed.displayName ?? feed.username}.',
        );
      }
      final todo = [
        for (final g in batch)
          if (g.review?.complete != true) g,
      ];
      total = todo.length;
      if (todo.isEmpty) return _end(BulkPhase.done, 'Up to date');
      phase = BulkPhase.reviewing;
      notifyListeners();
      final e = _running = await engine();
      for (final g in todo) {
        if (_cancel) break;
        // Live analysis on the Analyse screen can stop a search that is not
        // ours: continue the same game a few times before giving up.
        GameReview? partial = g.review;
        GameReview? result;
        for (var attempt = 0; attempt < _attempts && !_cancel; attempt++) {
          result = await runReview(
            engine: e,
            game: g.game,
            depth: depth(),
            resume: partial,
            isCancelled: () => _cancel,
          );
          if (result.complete) break;
          partial = result;
        }
        if (_cancel) break;
        if (result == null || !result.complete) {
          return _end(
            BulkPhase.failed,
            'The engine was busy with another analysis. Try again.',
          );
        }
        final done = g.copyWith(review: result);
        await store.upsert(done);
        await onReviewed?.call(done);
        reviewed++;
        notifyListeners();
      }
      _end(_cancel ? BulkPhase.stopped : BulkPhase.done, null);
    } on OnlineException catch (e) {
      _end(BulkPhase.failed, e.message);
    } on Object catch (e) {
      _end(BulkPhase.failed, 'The review stopped: $e');
    } finally {
      _running = null;
    }
  }

  /// The same as [start]; games already reviewed are skipped.
  Future<void> update(ChessSite site, String username, int games) =>
      start(site, username, games);

  /// Stops after the current search. Finished games stay saved.
  void stop() {
    if (!running) return;
    _cancel = true;
    _running?.stop();
  }

  void _end(BulkPhase p, String? text) {
    phase = p;
    message = text;
    notifyListeners();
  }

  /// Saves the games not stored yet and returns the stored version of every
  /// game in [pgns] that the player took part in.
  Future<List<SavedGame>> _save(GameFeed feed, List<String> pgns) async {
    final existing = <String, SavedGame>{
      for (final g in store.games)
        if (g.profile == feed.key) OnlineGame(g.game).id: g,
    };
    final batch = <SavedGame>[];
    final fresh = <SavedGame>[];
    final refreshed = <SavedGame>[];
    final now = DateTime.now();
    var i = 0;
    for (final pgn in pgns) {
      final ChessGame game;
      try {
        game = ChessGame.fromPgn(pgn);
      } on FormatException {
        continue; // a variant or broken record: skip it
      }
      final id = OnlineGame(game).id;
      final have = existing[id];
      if (have != null) {
        // Games saved before clocks were requested get their clock times now.
        // The moves are identical, so the stored review stays valid.
        final fill = game.clocks.isNotEmpty && have.game.clocks.isEmpty
            ? have.copyWith(pgn: pgn)
            : have;
        if (!identical(fill, have)) {
          existing[id] = fill;
          refreshed.add(fill);
        }
        batch.add(fill);
        continue;
      }
      final color = GameStore.detectColor(game, [feed.username]);
      if (color == null) continue;
      final saved = SavedGame(
        id: newId(),
        pgn: pgn,
        addedAt: now.add(Duration(microseconds: i++)),
        myColor: color,
        profile: feed.key,
      );
      existing[id] = saved;
      fresh.add(saved);
      batch.add(saved);
    }
    if (fresh.isNotEmpty) await store.addAll(fresh);
    if (refreshed.isNotEmpty) {
      try {
        await store.replaceAll(refreshed);
      } on Object {
        // best effort: without the write there are just no clocks yet
      }
    }
    return batch;
  }
}
