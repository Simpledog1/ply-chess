// Player profiles and pictures: which games are looked up, caching, serial
// requests, missing accounts, failures, rate limits, offline use and the
// right picture beside the right player.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/online/profiles.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/player_avatar.dart';
import 'package:ply/ui/services.dart';

/// A 1×1 PNG.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAF'
  'BQIAX8jx0gAAAABJRU5ErkJggg==',
);

/// A pretend Chess.com: `ann` and `bob` have pictures, `cat` has none,
/// anyone else does not exist.
class FakeSite {
  final requests = <Uri>[];
  int status = 200;
  bool offline = false;
  int running = 0;
  int mostAtOnce = 0;

  Future<HttpReply> get(Uri uri, String accept) async {
    requests.add(uri);
    running++;
    mostAtOnce = running > mostAtOnce ? running : mostAtOnce;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    running--;
    if (offline) throw const SocketException('offline');
    if (status != 200) return HttpReply(status, '{}');
    final user = uri.pathSegments.contains('stats')
        ? uri.pathSegments[uri.pathSegments.length - 2]
        : uri.pathSegments.last;
    if (!['ann', 'bob', 'cat'].contains(user)) {
      return const HttpReply(404, '{}');
    }
    if (uri.path.endsWith('/stats')) {
      return const HttpReply(200, '{"chess_blitz":{"last":{"rating":1500}}}');
    }
    return HttpReply(
      200,
      jsonEncode({
        'username': user,
        if (user == 'ann') 'title': 'WGM',
        if (user == 'ann') 'name': 'Ann Example',
        if (user != 'cat') 'avatar': 'https://images.chesscomfiles.com/$user',
      }),
    );
  }

  Future<Uint8List?> bytes(Uri uri) async => png;
}

void main() {
  late Directory dir;
  late FakeSite site;
  var now = DateTime(2026, 12, 7);

  ProfileStore store() =>
      ProfileStore(dir, get: site.get, bytes: site.bytes, clock: () => now);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_profiles');
    site = FakeSite();
    now = DateTime(2026, 12, 7);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('only Chess.com and Lichess games are looked up', () {
    expect(gameSite({'Site': 'Chess.com'}), ChessSite.chessCom);
    expect(
      gameSite({'Link': 'https://www.chess.com/game/live/1'}),
      ChessSite.chessCom,
    );
    expect(gameSite({'Site': 'https://lichess.org/abc'}), ChessSite.lichess);
    expect(gameSite({'Site': 'Paris FRA'}), isNull);
    expect(gameSite({'Site': '?'}), isNull);
    expect(gameSite({'Site': 'https://notchess.com/x'}), isNull);
    expect(gameSite({}), isNull);
  });

  test('each player gets their own profile, one request at a time', () async {
    final p = store();
    for (final u in ['Ann', 'bob', 'cat', 'nobody']) {
      p.request(ChessSite.chessCom, u);
      p.request(ChessSite.chessCom, u); // already queued
    }
    p.request(ChessSite.chessCom, 'Duke Karl / Count'); // not a username
    await p.idle();
    expect(site.mostAtOnce, 1);
    final ann = p.lookup(ChessSite.chessCom, 'ANN')!;
    expect((ann.title, ann.name), ('WGM', 'Ann Example'));
    expect(ann.ratings, {'Blitz': 1500});
    expect(p.avatarOf(ann)!.path, contains('ann_'));
    expect(
      p.avatarOf(p.lookup(ChessSite.chessCom, 'bob'))!.path,
      contains('bob_'),
    );
    expect(p.avatarOf(p.lookup(ChessSite.chessCom, 'cat')), isNull);
    expect(p.lookup(ChessSite.chessCom, 'nobody')!.found, isFalse);
    // Four profiles and three stats requests; nothing repeated.
    expect(site.requests, hasLength(7));
    for (final u in ['ann', 'bob', 'cat', 'nobody']) {
      p.request(ChessSite.chessCom, u);
    }
    await p.idle();
    expect(site.requests, hasLength(7));
  });

  test('cached pictures work offline and refresh after a day', () async {
    final first = store();
    first.request(ChessSite.chessCom, 'ann');
    await first.idle();
    site.offline = true;
    final again = store();
    await again.load();
    expect(again.avatarOf(again.lookup(ChessSite.chessCom, 'ann')), isNotNull);
    now = now.add(const Duration(days: 2));
    again.request(ChessSite.chessCom, 'ann');
    again.request(ChessSite.chessCom, 'bob');
    await again.idle();
    // The failed refresh keeps the old picture; bob stays unknown.
    expect(again.avatarOf(again.lookup(ChessSite.chessCom, 'ann')), isNotNull);
    expect(again.lookup(ChessSite.chessCom, 'bob'), isNull);
    // No hammering while offline.
    final count = site.requests.length;
    again.request(ChessSite.chessCom, 'bob');
    await again.idle();
    expect(site.requests, hasLength(count));
  });

  test('HTTP 429 pauses every request, then carries on', () async {
    final p = store();
    site.status = 429;
    p.request(ChessSite.chessCom, 'ann');
    p.request(ChessSite.chessCom, 'bob');
    await p.idle();
    expect(site.requests, hasLength(1));
    expect(p.lookup(ChessSite.chessCom, 'ann'), isNull);
    site.status = 200;
    now = now.add(const Duration(minutes: 2));
    p.request(ChessSite.chessCom, 'bob');
    await p.idle();
    expect(p.lookup(ChessSite.chessCom, 'bob')!.found, isTrue);
  });

  test('Lichess profiles keep title, ratings and no picture', () async {
    final p = ProfileStore(
      dir,
      get: (uri, accept) async => const HttpReply(
        200,
        '{"title":"FM","profile":{"realName":"Dee"},"perfs":'
        '{"blitz":{"games":40,"rating":2300},'
        '"rapid":{"games":0,"rating":1500}}}',
      ),
    );
    p.request(ChessSite.lichess, 'dee');
    await p.idle();
    final d = p.lookup(ChessSite.lichess, 'dee')!;
    expect((d.title, d.name, d.avatarFile), ('FM', 'Dee', null));
    expect(d.ratings, {'Blitz': 2300});
  });

  test('clearing removes profiles and pictures', () async {
    final p = store();
    p.request(ChessSite.chessCom, 'ann');
    await p.idle();
    await p.clear();
    expect(p.size, 0);
    expect(Directory('${dir.path}/avatars').existsSync(), isFalse);
  });

  testWidgets('the right picture sits beside the right player', (tester) async {
    final settings = Settings(dir);
    final games = GameStore(dir);
    final engine = EngineService();
    final profiles = store();
    await tester.runAsync(() async {
      profiles.request(ChessSite.chessCom, 'ann');
      profiles.request(ChessSite.chessCom, 'bob');
      await profiles.idle();
    });
    final analysis = AnalysisController(
      engine: engine,
      store: games,
      settings: settings,
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: games,
        settings: settings,
        engine: engine,
        analysis: analysis,
        browser: GamesBrowser(settings: settings),
        training: TrainingController(
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
        ),
        profiles: profiles,
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );

    /// Avatar file names, top card first.
    List<String?> shown() {
      final cards = find.byType(PlayerAvatar).evaluate().toList()
        ..sort(
          (a, b) => tester
              .getTopLeft(find.byWidget(a.widget))
              .dy
              .compareTo(tester.getTopLeft(find.byWidget(b.widget)).dy),
        );
      return [
        for (final c in cards)
          (c.widget as PlayerAvatar).image?.uri.pathSegments.last.split('_')[0],
      ];
    }

    analysis.load(
      ChessGame.fromPgn(
        '[Site "Chess.com"]\n[White "Ann"]\n[Black "Bob"]\n\n1. e4 e5',
      ),
    );
    await tester.pump();
    expect(shown(), ['bob', 'ann']); // White at the bottom
    expect(find.text('WGM'), findsOneWidget);
    analysis.flip();
    await tester.pump();
    expect(shown(), ['ann', 'bob']);
    // The same names in a PGN from elsewhere get neutral avatars.
    analysis.load(
      ChessGame.fromPgn('[White "Ann"]\n[Black "Bob"]\n\n1. e4 e5'),
    );
    await tester.pump();
    expect(shown(), [null, null]);
  });
}
