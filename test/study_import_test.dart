// Importing repertoires: study links, YouTube descriptions, and every way a
// page can disappoint, which must end in a message and never in an error.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/online/study_import.dart';

import 'repertoire_test.dart' show study;

const video = 'https://www.youtube.com/watch?v=abcdefghijk';

/// A YouTube page as far as kiv reads it.
String page(String title, String description) =>
    '<html><script>var a = {"title":"Menu"};'
    'var r = {"videoDetails":{"videoId":"abcdefghijk",'
    '"title":${jsonEncode(title)},'
    '"shortDescription":${jsonEncode(description)}}};</script></html>';

/// Answers by path; anything else is a 404. Throwing answers throw.
HttpGet web(Map<String, HttpReply Function()> pages, [List<Uri>? asked]) =>
    (uri, accept) async {
      asked?.add(uri);
      return pages[uri.path]?.call() ?? const HttpReply(404, '');
    };

HttpGet youtube(String html, {int status = 200}) => web({
  '/watch': () => HttpReply(status, html),
  '/oembed': () => HttpReply(200, jsonEncode({'title': 'Beat the Caro'})),
  '/api/study/AbCd1234.pgn': () => const HttpReply(200, study),
});

void main() {
  test('study links in all their forms', () {
    for (final url in [
      'https://lichess.org/study/AbCd1234',
      'lichess.org/study/AbCd1234/',
      'https://lichess.org/study/AbCd1234/ZyXw9876#4',
      'https://lichess.org/study/embed/AbCd1234/ZyXw9876',
      'https://lichess.org/api/study/AbCd1234.pgn',
    ]) {
      expect(lichessStudyIds(url), ['AbCd1234'], reason: url);
    }
    expect(lichessStudyIds('https://lichess.org/study/search?q=a'), isEmpty);
    expect(lichessStudyIds('https://lichess.org/AbCd1234'), isEmpty);
  });

  test('YouTube links in all their forms', () {
    for (final url in [
      video,
      'https://m.youtube.com/watch?app=desktop&v=abcdefghijk&t=10s',
      'https://youtu.be/abcdefghijk?si=x',
      'youtube.com/shorts/abcdefghijk',
      'https://www.youtube.com/live/abcdefghijk',
    ]) {
      expect(youtubeVideoId(url), 'abcdefghijk', reason: url);
    }
    expect(youtubeVideoId('https://www.youtube.com/@GothamChess'), isNull);
  });

  test('a study is fetched whole and named', () async {
    final asked = <Uri>[];
    final r = await importRepertoire(
      ' https://lichess.org/study/AbCd1234/ZyXw9876 ',
      get: web({
        '/api/study/AbCd1234.pgn': () => const HttpReply(200, study),
      }, asked),
    );
    expect(asked.single.host, 'lichess.org');
    expect(r.found.single.name, 'Italian');
    expect(r.found.single.source, 'https://lichess.org/study/AbCd1234');
  });

  test('a private, missing or unreachable study says so', () async {
    Future<String?> message(HttpGet get) async => (await importRepertoire(
      'https://lichess.org/study/AbCd1234',
      get: get,
    )).message;
    expect(await message(web({})), contains('private'));
    expect(
      await message((u, a) async => const HttpReply(429, '')),
      contains('slow down'),
    );
    expect(
      await message((u, a) async => throw const SocketException('offline')),
      contains('Could not reach Lichess'),
    );
    expect(
      await message((u, a) async => const HttpReply(200, '<html>')),
      contains('no moves'),
    );
  });

  group('YouTube', () {
    test('a study link in the description is imported', () async {
      final r = await importRepertoire(
        video,
        get: youtube(
          page(
            'Caro',
            'Intro\nStudy: https://lichess.org/study/AbCd1234/ZyXw9876\n'
                'again lichess.org/study/AbCd1234 "quoted" \u2728',
          ),
        ),
      );
      expect(r.found.single.name, 'Italian');
    });

    test('a PGN in the description is imported', () async {
      for (final text in [
        'Moves:\n1. e4 c6 2. d4 d5 3. e5 Bf5 4. Nf3 e6\n\nSubscribe!',
        'PGN\n[Event "Caro"]\n[White "?"]\n\n1. e4 c6 2. d4 d5 3. e5 Bf5 *',
      ]) {
        final r = await importRepertoire(
          video,
          get: youtube(page('Caro', text)),
        );
        expect(r.found, hasLength(1), reason: text);
        expect(r.found.single.source, video);
      }
    });

    test('nothing in it: a search for the video\'s title', () async {
      final r = await importRepertoire(
        video,
        get: youtube(
          page(
            'Win with the Caro & more! #chess',
            '1. Subscribe\n2. Like\n0:00 Intro 1. e4 is good',
          ),
        ),
      );
      expect(r.found, isEmpty);
      expect(r.search!.host, 'lichess.org');
      expect(r.search!.path, '/study/search');
      expect(r.search!.queryParameters, {'q': 'Win with the Caro & more!'});
    });

    test('a study that cannot be read: why, and the search', () async {
      final r = await importRepertoire(
        video,
        get: youtube(page('Caro', 'lichess.org/study/XXXXXXXX')),
      );
      expect(r.message, contains('private'));
      expect(r.search, isNotNull);
    });

    test(
      'a consent wall, a broken page or an error: message and search',
      () async {
        for (final (html, status) in [
          ('<html>Before you continue to YouTube</html>', 200),
          ('{"videoDetails":{"videoId":"x","title":"cut off', 200),
          (r'"shortDescription":"bad \x escape"', 200),
          ('', 200),
          ('blocked', 429),
        ]) {
          final r = await importRepertoire(
            video,
            get: youtube(html, status: status),
          );
          expect(r.found, isEmpty, reason: html);
          expect(r.message, isNotNull);
          expect(r.search!.queryParameters, {'q': 'Beat the Caro'});
        }
      },
    );

    test('offline: still a message and a place to look', () async {
      final r = await importRepertoire(
        video,
        get: (u, a) async => throw const SocketException('offline'),
      );
      expect(r.message, isNotNull);
      expect('${r.search}', 'https://lichess.org/study');
    });
  });

  test('PGN text, another link, and nonsense', () async {
    Future<HttpReply> none(Uri u, String a) => fail('no request for $u');
    final r = await importRepertoire(study, get: none);
    expect(r.found.single.name, 'Italian');
    // A PGN that mentions a link is still a PGN.
    final linked = await importRepertoire(
      '[Site "https://lichess.org/study/AbCd1234"]\n\n1. e4 e5 *',
      get: none,
    );
    expect(linked.found, hasLength(1));
    for (final bad in ['', 'hello there', 'https://example.com/x']) {
      final b = await importRepertoire(bad, get: none);
      expect(b.found, isEmpty);
      expect(b.message, isNotNull);
    }
  });

  test('the real sites', () async {
    final r = await importRepertoire('https://lichess.org/study/7n4Qnz2D');
    expect(r.found, hasLength(1), reason: r.message);
    final y = await importRepertoire(
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
    expect(y.search!.queryParameters['q'], contains('Never Gonna'));
    expect(y.message, contains('has no Lichess study'));
  }, skip: Platform.environment['PLY_ONLINE'] != '1');
}
