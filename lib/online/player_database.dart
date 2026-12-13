import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';

import 'online_games.dart';

enum Speed {
  bullet('Bullet'),
  blitz('Blitz'),
  rapid('Rapid'),
  classical('Classical'),
  daily('Daily');

  const Speed(this.label);
  final String label;

  /// From a PGN TimeControl such as `600+5` or `1/86400`, by the time a
  /// 40-move game would take.
  static Speed? of(String? control) {
    if (control == null) return null;
    // Lichess writes correspondence games as "-".
    if (control == '-' || control.contains('/')) return daily;
    final parts = control.split('+');
    final base = int.tryParse(parts.first);
    if (base == null) return null;
    final inc = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final total = base + 40 * inc;
    return total < 180
        ? bullet
        : total < 480
        ? blitz
        : total < 1500
        ? rapid
        : classical;
  }
}

enum Outcome { win, draw, loss }

final _header = RegExp(r'^\[(\w+) "(.*)"\]\s*$', multiLine: true);

/// The first word that names a kind of opening; the name up to it is the
/// family ("Sicilian Defense", "Italian Game").
final _family = RegExp(r'^.*?\b(Defense|Game|Opening|Gambit|Attack|System)\b');

/// One downloaded game, kept as text: moves are only read when it is opened,
/// so thousands of games stay light.
class PlayerGame {
  PlayerGame._(this.pgn, this._tags, this.side);

  factory PlayerGame(String pgn, String username) {
    final tags = {for (final m in _header.allMatches(pgn)) m[1]!: m[2]!};
    final white = tags['White']?.toLowerCase() == username.toLowerCase();
    return PlayerGame._(pgn, tags, white ? Side.white : Side.black);
  }

  final String pgn;
  final Map<String, String> _tags;

  /// The colour the looked-up player had.
  final Side side;

  String get opponent =>
      _tags[side == Side.white ? 'Black' : 'White'] ?? 'Unknown';
  String? get opponentRating =>
      _tags[side == Side.white ? 'BlackElo' : 'WhiteElo'];
  String get date => _tags['UTCDate'] ?? _tags['Date'] ?? '';
  Speed? get speed => Speed.of(_tags['TimeControl']);

  Outcome get outcome => switch (_tags['Result']) {
    '1-0' => side == Side.white ? Outcome.win : Outcome.loss,
    '0-1' => side == Side.black ? Outcome.win : Outcome.loss,
    _ => Outcome.draw,
  };

  /// Lichess names the opening; Chess.com only links to it.
  late final String opening = () {
    final named = _tags['Opening'];
    if (named != null && named != '?') return named;
    final slug = _tags['ECOUrl']?.split('/').last;
    if (slug == null) return 'Unknown opening';
    // The link ends with the moves ("...-Variation-6.Be3"): drop them.
    return slug.split(RegExp(r'-\d')).first.replaceAll('-', ' ');
  }();

  late final String family =
      _family.firstMatch(opening.split(':').first)?[0] ??
      opening.split(':').first;
}

/// Wins, draws and losses of a set of games.
class Score {
  int wins = 0;
  int draws = 0;
  int losses = 0;

  int get games => wins + draws + losses;

  /// Share of the points taken, 0–100.
  double get percent => games == 0 ? 0 : 100 * (wins + draws / 2) / games;

  void add(Outcome o) {
    switch (o) {
      case Outcome.win:
        wins++;
      case Outcome.draw:
        draws++;
      case Outcome.loss:
        losses++;
    }
  }

  static Score of(Iterable<PlayerGame> games) {
    final s = Score();
    for (final g in games) {
      s.add(g.outcome);
    }
    return s;
  }

  /// Scores per opening family, the most played first.
  static List<(String, Score)> byOpening(Iterable<PlayerGame> games) {
    final map = <String, Score>{};
    for (final g in games) {
      (map[g.family] ??= Score()).add(g.outcome);
    }
    return [for (final e in map.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.games.compareTo(a.$2.games));
  }
}

/// Downloads a player's public games, newest first.
class PlayerDatabase extends ChangeNotifier {
  PlayerDatabase({this._get});

  final HttpGet? _get;

  final games = <PlayerGame>[];
  String? name;
  ChessSite site = ChessSite.chessCom;
  bool loading = false;
  String? error;
  int _run = 0;

  /// Loads up to [limit] games (all of them when null). Games already
  /// received stay if it is stopped or the connection fails.
  Future<void> download(ChessSite site, String username, int? limit) async {
    final run = ++_run;
    games.clear();
    error = null;
    name = null;
    this.site = site;
    loading = true;
    notifyListeners();
    try {
      final feed = GameFeed(
        site,
        username,
        get: _get,
        // Lichess sends about 20 games a second: keep each request short.
        pageSize: site == ChessSite.lichess ? 100 : 200,
      );
      await feed.validate();
      if (run != _run) return;
      name = feed.displayName ?? feed.username;
      notifyListeners();
      while (feed.hasMore && (limit == null || games.length < limit)) {
        final pgns = await feed.nextPgns();
        if (run != _run) return;
        games.addAll([
          for (final p in pgns.take(
            limit == null ? pgns.length : limit - games.length,
          ))
            PlayerGame(p, feed.username),
        ]);
        notifyListeners();
      }
    } on OnlineException catch (e) {
      if (run == _run) error = e.message;
    } finally {
      if (run == _run) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void stop() {
    if (!loading) return;
    _run++;
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _run++;
    super.dispose();
  }

  // A download that finishes after the screen closed must not notify.
  @override
  void notifyListeners() {
    if (hasListeners) super.notifyListeners();
  }
}
