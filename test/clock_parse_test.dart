import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/insights.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/chess/chess_game.dart';

/// What the Chess.com public API returns for a live game: clock comments after
/// every move, an `ECO` code and an `ECOUrl`, but no `Opening` header.
const chessComPgn = '''
[Event "Live Chess"]
[Site "Chess.com"]
[Date "2026.12.01"]
[Round "-"]
[White "Ply_Tester"]
[Black "opp"]
[Result "1-0"]
[CurrentPosition "r1bqkbnr/pp1ppppp/2n5/2p5/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3"]
[Timezone "UTC"]
[ECO "B27"]
[ECOUrl "https://www.chess.com/openings/Sicilian-Defense-Open-Smith-Morra-Gambit-Accepted-3.Nf3"]
[UTCDate "2026.12.01"]
[UTCTime "18:30:05"]
[WhiteElo "1510"]
[BlackElo "1492"]
[TimeControl "600"]
[Termination "Ply_Tester won by resignation"]
[StartTime "18:30:05"]
[EndDate "2026.12.01"]
[EndTime "18:35:40"]
[Link "https://www.chess.com/game/live/123456"]

1. e4 {[%clk 0:09:59.9]} 1... c5 {[%clk 0:09:59.2]} 2. Nf3 {[%clk 0:09:58.4]} 2... Nc6 {[%clk 0:09:57.1]} 1-0''';

/// Lichess export with `clocks=true`: spaced comments, evals may sit next to
/// the clock, and increment time controls look like `600+5`.
const lichessPgn = '''
[Event "Rated Rapid game"]
[Site "https://lichess.org/AbCd1234"]
[Date "2026.12.02"]
[White "opp"]
[Black "Ply_Tester"]
[Result "0-1"]
[UTCDate "2026.12.02"]
[UTCTime "09:00:00"]
[WhiteElo "1500"]
[BlackElo "1520"]
[TimeControl "600+5"]
[ECO "B20"]
[Opening "Sicilian Defense"]
[Termination "Normal"]

1. e4 { [%clk 0:10:05] } 1... c5 { [%eval 0.2] [%clk 0:10:07] } 2. Nf3 { [%clk 0:10:08] } 2... d6 { [%clk 0:10:09] } 0-1''';

void main() {
  test('Chess.com clock comments are read per ply', () {
    final g = ChessGame.fromPgn(chessComPgn);
    expect(g.length, 4);
    expect(g.clocks, hasLength(4));
    expect(
      g.clocks[0],
      const Duration(minutes: 9, seconds: 59, milliseconds: 900),
    );
    expect(
      g.clocks[3],
      const Duration(minutes: 9, seconds: 57, milliseconds: 100),
    );
    expect(g.headers['TimeControl'], '600');
    expect(g.headers['Opening'], isNull);
  });

  test('Lichess clock comments, with an eval beside them, are read', () {
    final g = ChessGame.fromPgn(lichessPgn);
    expect(g.clocks, hasLength(4));
    expect(g.clocks[1], const Duration(minutes: 10, seconds: 7));
    expect(g.headers['TimeControl'], '600+5');
  });

  test('a PGN without clocks has none, and so does a daily game', () {
    expect(ChessGame.fromPgn('1. e4 e5 2. Nf3 *').clocks, isEmpty);
    final daily = ChessGame.fromPgn(
      '[TimeControl "1/86400"]\n\n1. e4 {[%clk 0:10:00]} e5 *',
    );
    expect(daily.headers['TimeControl'], '1/86400');
  });

  test('clocks survive export and a new move drops only the tail', () {
    final g = ChessGame.fromPgn(chessComPgn);
    final again = ChessGame.fromPgn(g.toPgn());
    expect(again.clocks, g.clocks);
    final longer = g.playUci(4, 'g1f3') ?? g.playUci(4, 'd2d4')!;
    expect(longer.clocks, hasLength(5));
    expect(longer.clocks.last, isNull);
    expect(g.withHeaders({'White': 'x'}).clocks, g.clocks);
  });

  test('Chess.com subsecond clocks round-trip through toPgn', () {
    final g = ChessGame.fromPgn(
      '[TimeControl "180"]\n\n'
      '1. d4 {[%clk 0:02:58.6]} 1... b6 {[%clk 0:02:59.2]} *',
    );
    expect(g.clocks, const [
      Duration(minutes: 2, seconds: 58, milliseconds: 600),
      Duration(minutes: 2, seconds: 59, milliseconds: 200),
    ]);
    final out = g.toPgn();
    expect(out, contains('[%clk 0:02:58.6]'));
    expect(out, contains('[%clk 0:02:59.2]'));
    expect(ChessGame.fromPgn(out).clocks, g.clocks);
  });

  test('a Lichess eval beside the clock keeps the clock, not the eval', () {
    final g = ChessGame.fromPgn(
      '[TimeControl "60+0"]\n\n1. d3 { [%eval -0.15] [%clk 0:01:00] } *',
    );
    expect(g.clocks, const [Duration(minutes: 1)]);
    final out = g.toPgn();
    expect(out, contains('[%clk 0:01:00]'));
    expect(out, isNot(contains('%eval')));
    expect(ChessGame.fromPgn(out).clocks, g.clocks);
  });

  group('opening names', () {
    final book = OpeningBook.parse([
      'eco\tname\tpgn\nB20\tSicilian Defense\t1. e4 c5\n'
          'B27\tSicilian Defense: Open\t1. e4 c5 2. Nf3\n',
    ]);
    final chessCom = ChessGame.fromPgn(chessComPgn);
    final lichess = ChessGame.fromPgn(lichessPgn);

    test('the Opening header comes first', () {
      expect(openingName(lichess, book: book), 'Sicilian Defense');
    });

    test('without it the book names the deepest position reached', () {
      expect(openingName(chessCom, book: book), 'Sicilian Defense: Open');
    });

    test('without a book the cleaned Chess.com ECOUrl is used', () {
      expect(
        openingName(chessCom),
        'Sicilian Defense Open Smith Morra Gambit Accepted',
      );
    });

    test('a bare PGN falls back to its ECO code, or to nothing', () {
      final eco = ChessGame.fromPgn('[ECO "B12"]\n\n1. e4 c6 *');
      expect(openingName(eco), 'B12');
      expect(openingName(ChessGame.fromPgn('[ECO "?"]\n\n1. a3 *')), isNull);
    });
  });
}
