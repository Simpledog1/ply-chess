import 'package:dartchess/dartchess.dart';

import '../analysis/eval.dart';

enum EndgameGoal {
  mate('Checkmate'),
  promote('Promote safely'),
  draw('Hold the draw');

  const EndgameGoal(this.label);
  final String label;
}

/// A textbook ending to play out against Stockfish. The player has the side
/// to move in [fen]. Each position's result was checked with Stockfish.
class EndgameDrill {
  const EndgameDrill(this.title, this.goal, this.fen, this.tip);
  final String title;
  final EndgameGoal goal;
  final String fen;
  final String tip;

  Side get player => Setup.parseFen(fen).turn;
}

const endgameDrills = [
  EndgameDrill(
    'Two rooks',
    EndgameGoal.mate,
    '4k3/8/8/8/8/8/8/R3K2R w - - 0 1',
    'Cut the king off with one rook and check with the other, like a ladder.',
  ),
  EndgameDrill(
    'King and queen',
    EndgameGoal.mate,
    '4k3/8/8/8/8/8/8/3QK3 w - - 0 1',
    'Shrink the king\'s box with the queen, then bring your king. '
        'Watch for stalemate.',
  ),
  EndgameDrill(
    'King and rook',
    EndgameGoal.mate,
    '4k3/8/8/8/8/8/8/R3K3 w - - 0 1',
    'Kings face to face, then check with the rook to push the king back.',
  ),
  EndgameDrill(
    'King and pawn: win',
    EndgameGoal.promote,
    '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1',
    'Keep your king in front of the pawn and take the squares ahead of it.',
  ),
  EndgameDrill(
    'King and pawn: draw',
    EndgameGoal.draw,
    '4k3/8/8/8/4P3/4K3/8/8 b - - 0 1',
    'Stay in front of the pawn and meet the white king face to face '
        '(the opposition).',
  ),
  EndgameDrill(
    'Lucena: building a bridge',
    EndgameGoal.promote,
    '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1',
    'Drive the enemy king further off, bring your rook to the fourth rank, '
        'and use it to block the checks.',
  ),
  EndgameDrill(
    'Philidor: rook defence',
    EndgameGoal.draw,
    '4k3/8/7r/4PK2/8/8/8/R7 b - - 0 1',
    'Keep your rook on the sixth rank until the pawn advances there, then '
        'check from behind.',
  ),
];

enum EndgameResult { playing, success, failure }

/// One attempt at a drill: applies moves and says when it is decided.
class EndgameGame {
  EndgameGame(this.drill)
    : position = Chess.fromSetup(Setup.parseFen(drill.fen));

  /// Player moves after which a held draw counts.
  static const holdMoves = 25;

  final EndgameDrill drill;
  Position position;
  final moves = <String>[];
  Move? lastMove;
  EndgameResult result = EndgameResult.playing;
  String? reason;
  int playerMoves = 0;
  bool _promoted = false;
  final _seen = <String, int>{};

  Side get player => drill.player;
  bool get over => result != EndgameResult.playing;
  bool get playersTurn => !over && position.turn == player;

  void _end(bool success, String why) {
    result = success ? EndgameResult.success : EndgameResult.failure;
    reason = why;
  }

  void play(NormalMove move) {
    if (over || !position.isLegal(move)) return;
    final mover = position.turn;
    position = position.play(move);
    moves.add(move.uci);
    lastMove = move;
    if (mover == player) {
      playerMoves++;
      if (move.promotion != null) _promoted = true;
    }
    final drawGoal = drill.goal == EndgameGoal.draw;
    final key = position.fen.split(' ').take(4).join(' ');
    final times = _seen[key] = (_seen[key] ?? 0) + 1;
    final drawn = position.isStalemate
        ? 'Stalemate'
        : position.isInsufficientMaterial
        ? 'Not enough material left to mate'
        : times >= 3
        ? 'The position repeated three times'
        : position.halfmoves >= 100
        ? 'Fifty moves passed without progress'
        : null;
    final mine = position.board.bySide(player);
    final theirs = position.board.bySide(player.opposite);
    if (position.isCheckmate) {
      _end(mover == player, mover == player ? 'Checkmate!' : 'You were mated.');
    } else if (drawn != null) {
      _end(drawGoal, '$drawn: a draw.');
    } else if (drawGoal) {
      if (theirs.intersect(position.board.pawns).isEmpty &&
          position.board.queens.intersect(theirs).isEmpty) {
        _end(true, 'The pawn is gone. Held!');
      } else if (mover != player && playerMoves >= holdMoves) {
        _end(true, 'You held for $holdMoves moves.');
      }
    } else if (drill.goal == EndgameGoal.promote) {
      final queen = mine.intersect(position.board.queens).isNotEmpty;
      if (_promoted && queen && mover != player) {
        _end(true, 'The pawn queened and survived.');
      } else if (!queen && mine.intersect(position.board.pawns).isEmpty) {
        _end(false, 'The pawn is gone.');
      }
    }
  }

  /// Stockfish's verdict on the position after the player's move: ends the
  /// attempt at once when that move threw the result away.
  void judge(Eval eval) {
    if (over) return;
    final mine = eval.winPercentFor(player);
    if (drill.goal == EndgameGoal.draw) {
      if (mine < 15) _end(false, 'That move lets the other side win.');
    } else if (mine < 70) {
      _end(false, 'That move lets the win slip.');
    }
  }
}
