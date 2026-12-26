import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../analysis/bulk_review.dart';
import '../analysis/insights.dart' show minGamesForInsights;
import '../chess/chess_game.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import 'online_games.dart';

/// A GET that can send cache validators ([defaultHttpGet]).
typedef ConditionalGet = Future<HttpReply> Function(
  Uri uri,
  String accept, {
  Map<String, String> headers,
});

/// Looks for games the player has just finished on Chess.com and Lichess,
/// saves them and has [reviewer] analyse them. It only ever asks for finished
/// games, and makes one request at a time.
///
/// [check] can be called by anything that suspects a new game: the app
/// opening, the window getting focus, the background timer (or, one day, a
/// Lichess `gameFinish` event). It decides itself whether it is too soon.
class GameWatcher extends ChangeNotifier {
  GameWatcher({
    required this.store,
    required this.settings,
    required this.reviewer,
    this.busy,
    this.onReviewed,
    this.afterCheck,
    ConditionalGet? get,
    DateTime Function()? clock,
  }) : _get = get ?? defaultHttpGet,
       _now = clock ?? DateTime.now;

  /// The least time between two checks, and between background checks.
  static const minGap = Duration(seconds: 60);
  static const pollEvery = Duration(seconds: 75);

  /// How long to stay away after a site says there are too many requests.
  static const backOff = Duration(minutes: 10);

  /// The most games imported at once (after a long break, for example).
  /// Update on Insights gets the older ones.
  static const maxNew = 20;

  final GameStore store;
  final Settings settings;

  /// Reviews the new games. It has an engine of its own, so it never stops an
  /// analysis on screen.
  final BulkReviewer reviewer;

  /// True while something else is importing games.
  final bool Function()? busy;

  /// Called with the games just reviewed, newest first.
  final Future<void> Function(List<SavedGame> games)? onReviewed;

  /// Called when a check is over, to free what the review used.
  final Future<void> Function()? afterCheck;
  final ConditionalGet _get;
  final DateTime Function() _now;

  /// True while Ply is in the tray, minimised or behind another window.
  bool background = false;

  /// When the last check that worked was made, and why the latest failed.
  DateTime? lastCheck;
  String? problem;

  bool _checking = false;
  DateTime? _notBefore;
  Timer? _timer;

  /// Validators of the monthly archives already gone through.
  final _seen = <Uri, HttpReply>{};

  /// Starts the background timer.
  void start() => _timer ??= Timer.periodic(pollEvery, (_) {
    if (background && settings.trayWatch) unawaited(check());
  });

  /// Whether finished games of [p] are imported. Unless the player chose, it
  /// is the account with the most reviewed games on each site: names that were
  /// only looked up (an opponent, say) are not watched.
  bool watches(Profile p) {
    if (!settings.saveHistory) return false;
    return settings.watched[p.key] ?? _mostReviewed(p.site) == p.key;
  }

  String? _mostReviewed(ChessSite site) {
    final counts = <String, int>{
      for (final p in settings.profiles)
        if (p.site == site) p.key: 0,
    };
    for (final g in store.games) {
      final n = counts[g.profile];
      if (n != null && g.review != null) counts[g.profile!] = n + 1;
    }
    String? best;
    for (final e in counts.entries) {
      if (e.value >= minGamesForInsights &&
          (best == null || e.value > counts[best]!)) {
        best = e.key;
      }
    }
    return best;
  }

  List<Profile> get accounts => settings.profiles.where(watches).toList();

  Future<void> check() async {
    final now = _now();
    if (_checking ||
        (_notBefore?.isAfter(now) ?? false) ||
        (busy?.call() ?? false)) {
      return;
    }
    final watching = accounts;
    if (watching.isEmpty) return;
    _checking = true;
    _notBefore = now.add(minGap);
    try {
      for (final p in watching) {
        final found = await _finishedGames(p);
        if (busy?.call() ?? false) return;
        final reviewed = await reviewer.reviewNew(
          p.site,
          p.username,
          found.pgns,
        );
        // Saved: these replies need not be read again.
        _seen.addAll(found.replies);
        final newest = found.newest;
        if (newest != null) {
          await settings.update((s) => s.watchedUntil[p.key] = newest);
        }
        if (reviewed.isNotEmpty) await onReviewed?.call(reviewed);
      }
      lastCheck = _now();
      problem = null;
    } on OnlineException catch (e) {
      problem = e.message;
    } on Object catch (e) {
      debugPrint('Ply: checking for new games failed: $e');
      problem = 'The check did not work';
    } finally {
      _checking = false;
      await afterCheck?.call();
      notifyListeners();
    }
  }

  Future<_Found> _finishedGames(Profile p) {
    final known = <String>{};
    var since = settings.watchedUntil[p.key];
    for (final g in store.games) {
      if (g.profile != p.key) continue;
      final o = OnlineGame(g.game);
      known.add(o.id);
      final at = o.playedAt;
      if (at != null && (since == null || at.isAfter(since))) since = at;
    }
    return p.site == ChessSite.chessCom
        ? _chessCom(p, since, known)
        : _lichess(p, since, known);
  }

  /// The month's archive holds finished games only. It is asked for with the
  /// validators of the last reply, so an unchanged one is not sent again.
  Future<_Found> _chessCom(
    Profile p,
    DateTime? since,
    Set<String> known,
  ) async {
    final now = _now().toUtc();
    final month = DateTime.utc(now.year, now.month);
    final found = <(DateTime, String)>[];
    final replies = <Uri, HttpReply>{};
    for (final m in [
      // Games finished just before the month changed.
      if (since == null || since.isBefore(month))
        DateTime.utc(now.year, now.month - 1),
      month,
    ]) {
      final uri = Uri.https(
        'api.chess.com',
        '/pub/player/${p.username.toLowerCase()}/games/'
            '${m.year}/${m.month.toString().padLeft(2, '0')}',
      );
      final old = _seen[uri];
      final r = await _fetch(p.site, uri, 'application/json', {
        HttpHeaders.ifNoneMatchHeader: ?old?.etag,
        HttpHeaders.ifModifiedSinceHeader: ?old?.lastModified,
      });
      // 404: no games that month (yet).
      if (r.status != 200) continue;
      replies[uri] = HttpReply(
        200,
        '',
        etag: r.etag,
        lastModified: r.lastModified,
      );
      final List<Object?> games;
      try {
        games = (jsonDecode(r.body) as Map)['games'] as List? ?? const [];
      } on Object {
        throw const OnlineException('Unexpected response from the server');
      }
      for (final g in games) {
        if (g case {
          'rules': 'chess',
          'pgn': final String pgn,
          'end_time': final int end,
        }) {
          // Not the entry's `url`, which can differ from the PGN's link.
          final link = RegExp(r'\[Link "([^"]+)"\]').firstMatch(pgn)?[1];
          if (known.contains(link)) continue;
          final at = DateTime.fromMillisecondsSinceEpoch(
            end * 1000,
            isUtc: true,
          );
          if (since == null || at.isAfter(since)) found.add((at, pgn));
        }
      }
    }
    found.sort((a, b) => b.$1.compareTo(a.$1));
    return _Found(
      [for (final g in found.take(maxNew)) g.$2],
      newest: found.firstOrNull?.$1,
      replies: replies,
    );
  }

  /// shortcut: Lichess filters by when a game started, so a correspondence
  /// game that began before the newest imported one is missed; Update on
  /// Insights gets it.
  Future<_Found> _lichess(
    Profile p,
    DateTime? since,
    Set<String> known,
  ) async {
    final r = await _fetch(
      p.site,
      Uri.https('lichess.org', '/api/games/user/${p.username.toLowerCase()}', {
        // Start times are kept in whole seconds: skip the game itself.
        if (since != null) 'since': '${since.millisecondsSinceEpoch + 1000}',
        'max': '$maxNew',
        'perfType': 'ultraBullet,bullet,blitz,rapid,classical,correspondence',
        'opening': 'true',
        'clocks': 'true',
        'evals': 'false',
        'finished': 'true',
        'ongoing': 'false',
      }),
      'application/x-chess-pgn',
    );
    if (r.status != 200) return _Found(const []);
    final pgns = <String>[];
    DateTime? newest;
    for (final pgn in splitPgn(r.body)) {
      final OnlineGame game;
      try {
        game = OnlineGame(ChessGame.fromPgn(pgn));
      } on FormatException {
        continue;
      }
      if (game.game.result == '*' || known.contains(game.id)) continue;
      pgns.add(pgn);
      final at = game.playedAt;
      if (at != null && (newest == null || at.isAfter(newest))) newest = at;
    }
    return _Found(pgns, newest: newest);
  }

  /// One GET. Returns 200, 304 and 404 replies; anything else is an error.
  Future<HttpReply> _fetch(
    ChessSite site,
    Uri uri,
    String accept, [
    Map<String, String> headers = const {},
  ]) async {
    final HttpReply r;
    try {
      r = await _get(uri, accept, headers: headers);
    } on TimeoutException {
      throw const OnlineException('The server took too long to answer');
    } on IOException {
      throw const OnlineException('No connection');
    }
    switch (r.status) {
      case 200 || 304 || 404:
        return r;
      case 429:
        _notBefore = _now().add(backOff);
        throw OnlineException('${site.label} asked Ply to wait');
      default:
        throw OnlineException('${site.label} returned an error (${r.status})');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// New games, newest first, with what to remember once they are saved.
class _Found {
  _Found(this.pgns, {this.newest, this.replies = const {}});
  final List<String> pgns;
  final DateTime? newest;
  final Map<Uri, HttpReply> replies;
}
