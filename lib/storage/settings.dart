import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../audio/sounds.dart';
import '../chess/move_speed.dart';
import '../online/online_games.dart';
import '../training/remediation.dart' show defaultThinkSeconds, thinkChoices;

enum ArrowMode {
  off('Disabled'),
  best('Best move'),
  all('All lines');

  const ArrowMode(this.label);
  final String label;
}

/// Board square colours.
enum BoardStyle {
  slate('Slate', Color(0xFF9DB1BE), Color(0xFF5E7889)),
  forest('Forest', Color(0xFFD7DFC9), Color(0xFF55806A)),
  walnut('Walnut', Color(0xFFEBD3AE), Color(0xFFAC7B54)),
  graphite('Graphite', Color(0xFFC9C7C2), Color(0xFF75726C)),
  mauve('Mauve', Color(0xFFDDD3EE), Color(0xFF8F78B5));

  const BoardStyle(this.label, this.light, this.dark);
  final String label;
  final Color light;
  final Color dark;
}

/// The built-in piece sets; each has its twelve files in
/// `assets/pieces/<name>/`.
enum PieceStyle {
  cburnett('Cburnett'),
  voxel('Voxel'),
  shogun('Shogun');

  const PieceStyle(this.label);
  final String label;
}

/// Where the "Load game from" box loads from.
enum LoadSource {
  pgn('PGN'),
  fen('FEN'),
  chessCom('Chess.com'),
  lichess('Lichess');

  const LoadSource(this.label);
  final String label;

  ChessSite? get site => switch (this) {
    LoadSource.chessCom => ChessSite.chessCom,
    LoadSource.lichess => ChessSite.lichess,
    _ => null,
  };
}

/// A remembered site + username. A username only identifies whose public
/// games to load; it does not prove the account belongs to you.
class Profile {
  Profile({required this.site, required this.username, DateTime? lastUsed})
    : lastUsed = lastUsed ?? DateTime.now();

  final ChessSite site;
  final String username;
  final DateTime lastUsed;

  String get key => profileKey(site, username);

  Map<String, dynamic> toJson() => {
    'site': site.name,
    'username': username,
    'lastUsed': lastUsed.toIso8601String(),
  };

  static Profile? fromJson(Map<String, dynamic> j) {
    final site = ChessSite.values.where((s) => s.name == j['site']).firstOrNull;
    final name = j['username'];
    if (site == null || name is! String) return null;
    return Profile(
      site: site,
      username: name,
      lastUsed: DateTime.tryParse(j['lastUsed'] as String? ?? ''),
    );
  }
}

/// Preferences and remembered profiles. Game records live elsewhere
/// (see GameStore), so settings never contain analysis data.
class Settings extends ChangeNotifier {
  Settings(this.dir);

  final Directory dir;

  ThemeMode themeMode = ThemeMode.dark;
  BoardStyle boardStyle = BoardStyle.slate;
  PieceStyle pieceStyle = PieceStyle.cburnett;

  /// The player's own board theme and piece set in use, by their id in
  /// CustomLooks. Null, or one that is gone, means [boardStyle] and
  /// [pieceStyle].
  String? customBoard, pieceSet;

  // Sound. [effectVolume] scales game and puzzle sounds under the master.
  bool soundOn = true;
  double soundVolume = 0.7;
  double effectVolume = 1;
  SoundTheme soundTheme = SoundTheme.board;
  Set<SoundCategory> mutedSounds = {};

  /// Library practice positions solved (puzzle ids) by older versions. Lesson
  /// progress now lives in `learning.json`; this is only read once, to carry
  /// it over, and kept so a downgrade still finds it.
  Set<String> libraryDone = {};

  /// Clean practice runs of each weak opening move being fixed.
  Map<String, int> openingRuns = {};
  List<String> usernames = [];
  int liveDepth = 22;
  bool timeLimitOn = false;
  int timeLimitSec = 3;
  int reviewDepth = 14;
  int deepReviewDepth = 20;
  int multiPv = 2;
  int threads = max(1, min(4, Platform.numberOfProcessors - 1));
  int hashMb = 64;
  bool showCoordinates = true;

  /// Say why a piece can't be moved (not your turn, game over).
  bool moveHints = false;

  /// Play out on the board why a wrong move in a trainer fails.
  bool demonstrateWrong = true;

  /// Seconds the board stays locked on rushed habit-drill positions; 0 is off.
  int thinkSeconds = defaultThinkSeconds;

  /// How fast replays, demonstrations and replies move the pieces.
  MoveSpeed get moveSpeed => MoveSpeed.current;
  set moveSpeed(MoveSpeed v) => MoveSpeed.current = v;
  ArrowMode arrows = ArrowMode.best;
  bool hideClassifications = false;
  ClassOptions classOptions = const ClassOptions();
  bool simpleNotation = false;
  Thresholds thresholds = const Thresholds();
  LoadSource loadSource = LoadSource.chessCom;

  /// Remembered profiles, most recently used first.
  List<Profile> profiles = [];
  String? currentProfile;

  /// Keep reviewed games on this computer. When off, games and analysis live
  /// only in memory until the app closes.
  bool saveHistory = true;

  /// Show the banner on Games that says whether games are being saved.
  bool showHistoryNotice = true;

  /// The games reviewed before bulk review fed Your blunders have been
  /// gone through (see backfillBlunders).
  bool blundersBackfilled = false;

  /// Accounts whose finished games are imported by themselves (profile key ->
  /// on or off). One that is missing gets GameWatcher's default.
  Map<String, bool> watched = {};

  /// When the newest imported game of each account was played, so that a game
  /// deleted from history does not come back.
  Map<String, DateTime> watchedUntil = {};

  /// Keep running in the tray when the window is closed, to watch for
  /// finished games (Windows).
  bool trayWatch = true;

  /// The "still running in the tray" note has been shown.
  bool trayNoteShown = false;

  /// How many recent games Insights downloads and reviews.
  int insightsGames = 100;

  /// Games fetched per page from Lichess / Chess.com.
  int pageSize = 20;

  Profile? get profile =>
      profiles.where((p) => p.key == currentProfile).firstOrNull;

  /// Usernames that count as "me" when detecting which side was played.
  List<String> get myNames => [
    ...usernames,
    for (final p in profiles) p.username,
  ];

  File get _file => File('${dir.path}/settings.json');

  Future<void> load() async {
    try {
      if (!await _file.exists()) return;
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      T pick<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
      T byName<T extends Enum>(List<T> values, String k, T fallback) =>
          values.where((v) => v.name == j[k]).firstOrNull ?? fallback;
      themeMode = byName(ThemeMode.values, 'themeMode', themeMode);
      boardStyle = byName(BoardStyle.values, 'boardStyle', boardStyle);
      pieceStyle = byName(PieceStyle.values, 'pieceStyle', pieceStyle);
      customBoard = pick<String?>('customBoard', null);
      pieceSet = pick<String?>('pieceSet', null);
      libraryDone = {
        if (j['libraryDone'] case final List done) ...done.whereType<String>(),
      };
      openingRuns = {
        if (j['openingRuns'] case final Map runs)
          for (final e in runs.entries)
            if (e.value case final int n) '${e.key}': n,
      };
      soundOn = pick('soundOn', soundOn);
      double volume(String k, double fallback) =>
          j[k] is num ? (j[k] as num).toDouble().clamp(0.0, 1.0) : fallback;
      soundVolume = volume('soundVolume', soundVolume);
      effectVolume = volume('effectVolume', effectVolume);
      soundTheme = byName(SoundTheme.values, 'soundTheme', soundTheme);
      mutedSounds = {
        for (final c in SoundCategory.values)
          if (j['mutedSounds'] case final List m when m.contains(c.name)) c,
      };
      usernames = (j['usernames'] as List?)?.cast<String>() ?? [];
      liveDepth = pick('liveDepth', liveDepth);
      timeLimitOn = pick('timeLimitOn', timeLimitOn);
      timeLimitSec = pick('timeLimitSec', timeLimitSec);
      reviewDepth = pick('reviewDepth', reviewDepth);
      deepReviewDepth = pick('deepReviewDepth', deepReviewDepth);
      multiPv = pick('multiPv', multiPv);
      threads = pick('threads', threads);
      hashMb = pick('hashMb', hashMb);
      showCoordinates = pick('showCoordinates', showCoordinates);
      moveHints = pick('moveHints', moveHints);
      demonstrateWrong = pick('demonstrateWrong', demonstrateWrong);
      final think = pick('thinkSeconds', thinkSeconds);
      if (thinkChoices.contains(think)) thinkSeconds = think;
      moveSpeed = byName(MoveSpeed.values, 'moveSpeed', MoveSpeed.normal);
      arrows = byName(ArrowMode.values, 'arrows', arrows);
      hideClassifications = pick('hideClassifications', hideClassifications);
      simpleNotation = pick('simpleNotation', simpleNotation);
      loadSource = byName(LoadSource.values, 'loadSource', loadSource);
      // Versions with history off by default wrote `saveHistory: false` for
      // everyone, so it only counts as a choice from someone who also hid the
      // banner that offered to turn it on.
      saveHistory = pick(
        'keepGames',
        !(j['saveHistory'] == false && j['showHistoryNotice'] == false),
      );
      showHistoryNotice = pick('showHistoryNotice', showHistoryNotice);
      blundersBackfilled = pick('blundersBackfilled', blundersBackfilled);
      watched = {
        if (j['watched'] case final Map m)
          for (final e in m.entries)
            if (e.value case final bool on) '${e.key}': on,
      };
      watchedUntil = {
        if (j['watchedUntil'] case final Map m)
          for (final e in m.entries)
            '${e.key}': ?DateTime.tryParse('${e.value}'),
      };
      trayWatch = pick('trayWatch', trayWatch);
      trayNoteShown = pick('trayNoteShown', trayNoteShown);
      insightsGames = pick('insightsGames', insightsGames);
      pageSize = pick('pageSize', pageSize);
      profiles = [
        for (final p in (j['profiles'] as List?) ?? const [])
          if (p is Map<String, dynamic>) ?Profile.fromJson(p),
      ];
      currentProfile = pick<String?>('currentProfile', null);
      if (j['classOptions'] is Map) {
        classOptions = ClassOptions.fromJson(
          j['classOptions'] as Map<String, dynamic>,
        );
      }
      if (j['thresholds'] is Map) {
        thresholds = Thresholds.fromJson(
          j['thresholds'] as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Unreadable settings fall back to defaults; nothing of value is lost.
    }
  }

  /// Remembers (or refreshes) a profile and makes it the current one.
  Future<Profile> useProfile(ChessSite site, String username) {
    final p = Profile(site: site, username: username);
    return update((s) {
      s.profiles = [p, ...s.profiles.where((x) => x.key != p.key)];
      s.currentProfile = p.key;
      s.loadSource = site == ChessSite.lichess
          ? LoadSource.lichess
          : LoadSource.chessCom;
    }).then((_) => p);
  }

  Future<void> forgetProfile(String key) => update((s) {
    s.profiles = s.profiles.where((p) => p.key != key).toList();
    if (s.currentProfile == key) s.currentProfile = null;
    s.watched.remove(key);
    s.watchedUntil.remove(key);
  });

  Future<void>? _writing;

  /// Applies [change] and saves. Saves run one at a time, each writing the
  /// settings as they are when it runs.
  Future<void> update(void Function(Settings s) change) async {
    change(this);
    notifyListeners();
    while (_writing != null) {
      await _writing!.catchError((Object _) {});
    }
    try {
      await (_writing = _write());
    } finally {
      _writing = null;
    }
  }

  Future<void> _write() async {
    await dir.create(recursive: true);
    await _file.writeAsString(
      jsonEncode({
        'themeMode': themeMode.name,
        'usernames': usernames,
        'liveDepth': liveDepth,
        'timeLimitOn': timeLimitOn,
        'timeLimitSec': timeLimitSec,
        'reviewDepth': reviewDepth,
        'deepReviewDepth': deepReviewDepth,
        'multiPv': multiPv,
        'threads': threads,
        'hashMb': hashMb,
        'showCoordinates': showCoordinates,
        'moveHints': moveHints,
        'demonstrateWrong': demonstrateWrong,
        'thinkSeconds': thinkSeconds,
        'moveSpeed': moveSpeed.name,
        'boardStyle': boardStyle.name,
        'pieceStyle': pieceStyle.name,
        if (customBoard != null) 'customBoard': customBoard,
        if (pieceSet != null) 'pieceSet': pieceSet,
        'soundOn': soundOn,
        'soundVolume': soundVolume,
        'effectVolume': effectVolume,
        'soundTheme': soundTheme.name,
        'mutedSounds': [for (final c in mutedSounds) c.name],
        'libraryDone': libraryDone.toList(),
        'openingRuns': openingRuns,
        'arrows': arrows.name,
        'hideClassifications': hideClassifications,
        'simpleNotation': simpleNotation,
        'loadSource': loadSource.name,
        'keepGames': saveHistory,
        'showHistoryNotice': showHistoryNotice,
        'blundersBackfilled': blundersBackfilled,
        'watched': watched,
        'watchedUntil': {
          for (final e in watchedUntil.entries)
            e.key: e.value.toIso8601String(),
        },
        'trayWatch': trayWatch,
        'trayNoteShown': trayNoteShown,
        'insightsGames': insightsGames,
        'pageSize': pageSize,
        'profiles': [for (final p in profiles) p.toJson()],
        'currentProfile': currentProfile,
        'classOptions': classOptions.toJson(),
        'thresholds': thresholds.toJson(),
      }),
    );
  }
}
