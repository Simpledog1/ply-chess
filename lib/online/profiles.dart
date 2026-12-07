/// Public player profiles (picture, title, name, current ratings) from the
/// official Chess.com and Lichess APIs, cached on disk so they appear again
/// offline and are not requested twice.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'online_games.dart';

typedef BytesGet = Future<Uint8List?> Function(Uri uri);

/// Downloads a picture (null on any failure or when over 2 MB).
Future<Uint8List?> defaultBytesGet(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(uri);
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'Ply (chess analysis app)',
    );
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return null;
    final out = BytesBuilder();
    await for (final chunk in response.timeout(const Duration(seconds: 15))) {
      out.add(chunk);
      if (out.length > 2 * 1024 * 1024) return null;
    }
    return out.takeBytes();
  } finally {
    client.close(force: true);
  }
}

/// Which site a game's player names belong to, from its own headers. Other
/// PGNs and local games have no site: their names are not accounts.
ChessSite? gameSite(Map<String, String> headers) {
  for (final key in ['Link', 'Site']) {
    final value = headers[key]?.toLowerCase().trim();
    if (value == null) continue;
    if (value == 'chess.com') return ChessSite.chessCom;
    final host = Uri.tryParse(value)?.host ?? '';
    if (host == 'chess.com' || host == 'www.chess.com') {
      return ChessSite.chessCom;
    }
    if (host == 'lichess.org') return ChessSite.lichess;
  }
  return null;
}

class PlayerProfile {
  const PlayerProfile({
    required this.site,
    required this.username,
    required this.fetchedAt,
    this.found = true,
    this.name,
    this.title,
    this.avatarUrl,
    this.avatarFile,
    this.ratings = const {},
  });

  final ChessSite site;

  /// Lower case: the account's identity.
  final String username;
  final DateTime fetchedAt;

  /// False when the site has no such account.
  final bool found;

  /// Real name the player published, if any.
  final String? name;
  final String? title;
  final String? avatarUrl;

  /// File name of the saved picture in the avatars folder.
  final String? avatarFile;
  final Map<String, int> ratings;

  Map<String, dynamic> toJson() => {
    'site': site.name,
    'user': username,
    'at': fetchedAt.toIso8601String(),
    'found': found,
    'name': ?name,
    'title': ?title,
    'avatarUrl': ?avatarUrl,
    'avatarFile': ?avatarFile,
    if (ratings.isNotEmpty) 'ratings': ratings,
  };

  factory PlayerProfile.fromJson(Map<String, dynamic> j) => PlayerProfile(
    site: ChessSite.values.byName(j['site'] as String),
    username: j['user'] as String,
    fetchedAt: DateTime.parse(j['at'] as String),
    found: j['found'] as bool? ?? true,
    name: j['name'] as String?,
    title: j['title'] as String?,
    avatarUrl: j['avatarUrl'] as String?,
    avatarFile: j['avatarFile'] as String?,
    ratings: (j['ratings'] as Map?)?.cast<String, int>() ?? const {},
  );
}

const _timeControls = ['bullet', 'blitz', 'rapid', 'classical'];

String _capital(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

class _RateLimited implements Exception {}

/// The profile cache and its one-request-at-a-time queue (Chess.com asks for
/// serial access). [lookup] never waits; [request] fetches in the
/// background and listeners are told when something arrives.
class ProfileStore extends ChangeNotifier {
  ProfileStore(
    this.dir, {
    HttpGet? get,
    BytesGet? bytes,
    DateTime Function()? clock,
  }) : _get = get ?? defaultHttpGet,
       _bytes = bytes ?? defaultBytesGet,
       _now = clock ?? DateTime.now;

  final Directory dir;
  final HttpGet _get;
  final BytesGet _bytes;
  final DateTime Function() _now;

  static const freshFor = Duration(hours: 24);

  /// Missing accounts are asked about again after this.
  static const missingFor = Duration(hours: 6);

  /// After a failed request (offline), and after HTTP 429.
  static const retryAfter = Duration(minutes: 5);
  static const rateLimitPause = Duration(minutes: 1);

  final _profiles = <String, PlayerProfile>{};
  final _failed = <String, DateTime>{};
  final _queue = Queue<(ChessSite, String)>();
  final _queued = <String>{};
  DateTime? _pausedUntil;
  Future<void>? _worker;

  File get _file => File('${dir.path}/profiles.json');
  Directory get _avatars => Directory('${dir.path}/avatars');

  int get size => _profiles.length;

  Future<void> load() async {
    try {
      if (!await _file.exists()) return;
      final j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      for (final p in j['profiles'] as List) {
        final profile = PlayerProfile.fromJson(p as Map<String, dynamic>);
        _profiles[profileKey(profile.site, profile.username)] = profile;
      }
      notifyListeners();
    } catch (_) {
      // Only a cache: start again.
      _profiles.clear();
    }
  }

  static bool _valid(String username) =>
      RegExp(r'^[A-Za-z0-9_-]{2,30}$').hasMatch(username);

  /// What is already known, however old (so it also works offline).
  PlayerProfile? lookup(ChessSite site, String username) =>
      _profiles[profileKey(site, username)];

  /// The saved picture of [profile], if it was downloaded.
  File? avatarOf(PlayerProfile? profile) {
    final name = profile?.avatarFile;
    if (name == null) return null;
    final file = File('${_avatars.path}/$name');
    return file.existsSync() ? file : null;
  }

  /// Fetches the profile later unless it is fresh, already queued, recently
  /// failed or not a possible username. Safe to call from a build method.
  void request(ChessSite site, String username) {
    if (!_valid(username)) return;
    final key = profileKey(site, username);
    final now = _now();
    final known = _profiles[key];
    if (known != null &&
        now.difference(known.fetchedAt) <
            (known.found ? freshFor : missingFor)) {
      return;
    }
    final failed = _failed[key];
    if (failed != null && now.difference(failed) < retryAfter) return;
    if (!_queued.add(key)) return;
    _queue.add((site, username.toLowerCase()));
    _worker ??= Future(_work);
  }

  /// Completes when the queue is empty or paused (for tests).
  Future<void> idle() => _worker ?? Future.value();

  Future<void> _work() async {
    try {
      while (_queue.isNotEmpty) {
        final pause = _pausedUntil;
        if (pause != null && _now().isBefore(pause)) {
          // Keep nothing queued; screens ask again when they next draw.
          _queue.clear();
          _queued.clear();
          return;
        }
        final (site, user) = _queue.removeFirst();
        final key = profileKey(site, user);
        try {
          _profiles[key] = await _fetch(site, user);
          _failed.remove(key);
          await _save();
        } on _RateLimited {
          _pausedUntil = _now().add(rateLimitPause);
        } catch (_) {
          // Offline or a bad answer: keep whatever was cached.
          _failed[key] = _now();
        } finally {
          _queued.remove(key);
        }
        notifyListeners();
      }
    } finally {
      _worker = null;
    }
  }

  Future<Map<String, dynamic>?> _json(Uri uri) async {
    final reply = await _get(uri, 'application/json');
    if (reply.status == 429) throw _RateLimited();
    if (reply.status == 404 || reply.status == 410) return null;
    if (reply.status != 200) throw HttpException('HTTP ${reply.status}');
    return jsonDecode(reply.body) as Map<String, dynamic>;
  }

  Future<PlayerProfile> _fetch(ChessSite site, String user) async {
    final lichess = site == ChessSite.lichess;
    final j = await _json(
      lichess
          ? Uri.https('lichess.org', '/api/user/$user')
          : Uri.https('api.chess.com', '/pub/player/$user'),
    );
    if (j == null) {
      return PlayerProfile(
        site: site,
        username: user,
        fetchedAt: _now(),
        found: false,
      );
    }
    final ratings = <String, int>{};
    String? name, avatarUrl, avatarFile;
    if (lichess) {
      final profile = j['profile'];
      name = profile is Map ? _text(profile['realName']) : null;
      final perfs = j['perfs'];
      for (final t in _timeControls) {
        final perf = perfs is Map ? perfs[t] : null;
        // A rating with no games behind it is only the starting value.
        if (perf is Map && (perf['games'] as int? ?? 0) > 0) {
          ratings[_capital(t)] = perf['rating'] as int;
        }
      }
    } else {
      name = _text(j['name']);
      avatarUrl = _text(j['avatar']);
      if (avatarUrl != null) {
        avatarFile = await _download(user, avatarUrl);
      }
      try {
        final stats = await _json(
          Uri.https('api.chess.com', '/pub/player/$user/stats'),
        );
        for (final t in _timeControls) {
          final entry = stats?['chess_$t'];
          final last = entry is Map ? entry['last'] : null;
          if (last is Map && last['rating'] is int) {
            ratings[_capital(t)] = last['rating'] as int;
          }
        }
      } on _RateLimited {
        rethrow;
      } catch (_) {
        // Ratings are optional.
      }
    }
    return PlayerProfile(
      site: site,
      username: user,
      fetchedAt: _now(),
      name: name,
      title: _text(j['title']),
      avatarUrl: avatarUrl,
      avatarFile: avatarFile,
      ratings: ratings,
    );
  }

  /// Saves the picture the API pointed to. An unchanged one is kept.
  Future<String?> _download(String user, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final old = _profiles[profileKey(ChessSite.chessCom, user)];
    if (old?.avatarUrl == url && avatarOf(old) != null) return old!.avatarFile;
    try {
      final data = await _bytes(uri);
      if (data == null || data.isEmpty) return old?.avatarFile;
      await _avatars.create(recursive: true);
      // A new name for a new picture, so no stale image is shown.
      final name = '${user}_${url.hashCode.toUnsigned(32)}.img';
      await File('${_avatars.path}/$name').writeAsBytes(data, flush: true);
      final previous = old?.avatarFile;
      if (previous != null && previous != name) {
        final file = File('${_avatars.path}/$previous');
        if (await file.exists()) await file.delete();
      }
      return name;
    } catch (_) {
      return old?.avatarFile;
    }
  }

  Future<void> _save() async {
    await dir.create(recursive: true);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'profiles': [for (final p in _profiles.values) p.toJson()],
      }),
      flush: true,
    );
    await tmp.rename(_file.path);
  }

  /// Forgets every cached profile and picture.
  Future<void> clear() async {
    _queue.clear();
    _queued.clear();
    await idle();
    _profiles.clear();
    _failed.clear();
    if (await _file.exists()) await _file.delete();
    if (await _avatars.exists()) await _avatars.delete(recursive: true);
    notifyListeners();
  }
}
