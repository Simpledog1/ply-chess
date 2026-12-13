// The player database: games are downloaded up to a limit and summed up.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/online/player_database.dart';

String pgn(int i, String white, String black, String result, String extra) =>
    '[Event "g$i"]\n[White "$white"]\n[Black "$black"]\n[Result "$result"]\n'
    '[UTCDate "2026.01.01"]\n[UTCTime "10:00:0$i"]\n$extra\n\n1. e4 e5 $result';

void main() {
  test('reads colour, result, speed and opening from the headers', () {
    final a = PlayerGame(
      pgn(
        1,
        'Ann',
        'Bob',
        '1-0',
        '[TimeControl "600+5"]\n[ECOUrl "https://www.chess.com/openings/Sicilian-Defense-Najdorf-Variation-6.Be3"]',
      ),
      'ann',
    );
    expect(a.side, Side.white);
    expect(a.outcome, Outcome.win);
    expect(a.opponent, 'Bob');
    expect(a.speed, Speed.rapid);
    expect(a.opening, 'Sicilian Defense Najdorf Variation');
    expect(a.family, 'Sicilian Defense');

    final b = PlayerGame(
      pgn(
        2,
        'Bob',
        'Ann',
        '1-0',
        '[TimeControl "60+0"]\n[Opening "Italian Game: Classical"]',
      ),
      'Ann',
    );
    expect(b.side, Side.black);
    expect(b.outcome, Outcome.loss);
    expect(b.speed, Speed.bullet);
    expect(b.family, 'Italian Game');

    final score = Score.of([a, b]);
    expect((score.wins, score.losses, score.percent), (1, 1, 50.0));
  });

  test('downloads up to the limit and reports an unknown player', () async {
    final db = PlayerDatabase(
      get: (uri, accept) async => uri.path.startsWith('/api/user/nobody')
          ? const HttpReply(404, '')
          : uri.path.startsWith('/api/user/')
          ? const HttpReply(200, '{"username":"Ann"}')
          : HttpReply(
              200,
              [for (var i = 1; i < 6; i++) pgn(i, 'Ann', 'Bob', '1-0', '')]
                  .join('\n\n'),
            ),
    )..addListener(() {});
    await db.download(ChessSite.lichess, 'ann', 3);
    expect(db.games, hasLength(3));
    expect(db.name, 'Ann');
    expect(db.loading, isFalse);

    await db.download(ChessSite.lichess, 'nobody', null);
    expect(db.games, isEmpty);
    expect(db.error, 'No Lichess player named "nobody"');
  });
}
