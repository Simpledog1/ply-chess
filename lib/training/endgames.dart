import 'package:dartchess/dartchess.dart';

import '../analysis/eval.dart';

/// What the player must achieve: win the position or hold the draw.
enum EndgameGoal {
  win('Win'),
  draw('Hold the draw');

  const EndgameGoal(this.label);
  final String label;
}

/// How a win is recognised.
enum EndgameFinish {
  /// Only checkmate counts (every basic mating drill).
  mate,

  /// Checkmate, a queen that survives, or the enemy's army captured.
  convert,
}

/// One textbook ending to play out against Stockfish. The player has the side
/// to move in [fen]. Each position is checked by `test/endgame_verify_test.dart`.
class EndgameDrill {
  const EndgameDrill({
    required this.id,
    required this.title,
    required this.goal,
    required this.fen,
    required this.hint,
    this.finish = EndgameFinish.convert,
    this.par,
    this.holdMoves = 25,
  });

  /// Stable key for saved progress; never reuse or rename one.
  final String id;
  final String title;
  final EndgameGoal goal;
  final String fen;

  /// One sentence naming the idea.
  final String hint;
  final EndgameFinish finish;

  /// A good number of player moves for a win; null when it varies.
  final int? par;

  /// Player moves after which a held draw counts.
  final int holdMoves;

  Side get player => Setup.parseFen(fen).turn;

  /// What is asked, for the panel: "Checkmate", "Win" or "Hold the draw".
  String get objective =>
      goal == EndgameGoal.win && finish == EndgameFinish.mate
      ? 'Checkmate'
      : goal.label;
}

enum EndgameResult { playing, success, failure }

/// One attempt at a drill: applies moves and says when it is decided.
///
/// [player] is the drill's side unless the other side is being practised;
/// that is a "practice" game, which only ends in mate or a draw and is
/// never counted.
class EndgameGame {
  EndgameGame(this.drill, {Side? player})
    : player = player ?? drill.player,
      position = Chess.fromSetup(Setup.parseFen(drill.fen)) {
    final board = position.board;
    _hadPawns = board.bySide(this.player).intersect(board.pawns).isNotEmpty;
    final enemy = board.bySide(this.player.opposite);
    _enemyHadPawns = enemy.intersect(board.pawns).isNotEmpty;
    _enemyHadArmy = enemy.size > 1;
  }

  /// The win percentage (for the player) below which a move is called a
  /// slip, in a win drill and a draw drill. A win drill is judged leniently:
  /// the hardest ones start near +2.0, which is only about 68%.
  static const winFloor = 58.0;
  static const drawFloor = 15.0;

  final EndgameDrill drill;
  final Side player;
  Position position;
  final moves = <String>[];
  Move? lastMove;
  EndgameResult result = EndgameResult.playing;
  String? reason;
  int playerMoves = 0;

  /// Help taken, which stops a solve counting as clean.
  int hints = 0;
  int takeBacks = 0;

  /// Bumped by [takeBack], so an engine reply that was already on its way
  /// can tell it is out of date.
  int revision = 0;

  bool _promoted = false;
  late final bool _hadPawns;
  late final bool _enemyHadPawns;
  late final bool _enemyHadArmy;
  final _seen = <String, int>{};
  final _history = <_Snapshot>[];

  bool get practice => player != drill.player;
  bool get clean => hints == 0 && takeBacks == 0 && !practice;
  bool get over => result != EndgameResult.playing;
  bool get playersTurn => !over && position.turn == player;
  bool get canTakeBack => _history.isNotEmpty;

  void _end(bool success, String why) {
    result = success ? EndgameResult.success : EndgameResult.failure;
    reason = why;
  }

  /// Undoes the player's last move and everything after it.
  bool takeBack() {
    if (_history.isEmpty) return false;
    final s = _history.removeLast();
    position = s.position;
    moves.removeRange(s.moveCount, moves.length);
    lastMove = s.lastMove;
    playerMoves = s.playerMoves;
    _promoted = s.promoted;
    _seen
      ..clear()
      ..addAll(s.seen);
    result = EndgameResult.playing;
    reason = null;
    takeBacks++;
    revision++;
    return true;
  }

  void play(NormalMove move) {
    if (over || !position.isLegal(move)) return;
    final mover = position.turn;
    if (mover == player) _history.add(_Snapshot(this));
    position = position.play(move);
    moves.add(move.uci);
    lastMove = move;
    if (mover == player) {
      playerMoves++;
      if (move.promotion != null) _promoted = true;
    }
    final draw = drill.goal == EndgameGoal.draw;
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
    final board = position.board;
    final mine = board.bySide(player);
    final theirs = board.bySide(player.opposite);
    if (position.isCheckmate) {
      _end(mover == player, mover == player ? 'Checkmate!' : 'You were mated.');
    } else if (drawn != null) {
      _end(draw || practice, '$drawn: a draw.');
    } else if (practice) {
      // Only mate or a draw ends a practice game.
    } else if (draw) {
      if (_enemyHadPawns &&
          theirs.intersect(board.pawns).isEmpty &&
          theirs.intersect(board.queens).isEmpty) {
        _end(true, 'The pawn is gone. Held!');
      } else if (mover != player && playerMoves >= drill.holdMoves) {
        _end(true, 'You held for ${drill.holdMoves} moves.');
      }
    } else if (drill.finish == EndgameFinish.convert) {
      final queen = mine.intersect(board.queens).isNotEmpty;
      if (_promoted && queen && mover != player) {
        _end(true, 'The pawn queened and survived.');
      } else if (_enemyHadArmy && theirs.size == 1) {
        _end(true, 'Every enemy piece is gone.');
      } else if (_hadPawns && !queen && mine.intersect(board.pawns).isEmpty) {
        _end(false, 'The pawn is gone.');
      }
    }
  }

  /// Stockfish's verdict on the position after the player's move: ends the
  /// attempt at once when that move threw the result away.
  void judge(Eval eval) {
    if (over || practice) return;
    final mine = eval.winPercentFor(player);
    if (drill.goal == EndgameGoal.draw) {
      if (mine < drawFloor) _end(false, 'That move lets the other side win.');
    } else if (mine < winFloor) {
      _end(false, 'That move lets the win slip.');
    }
  }
}

/// The state before one of the player's moves, for [EndgameGame.takeBack].
class _Snapshot {
  _Snapshot(EndgameGame g)
    : position = g.position,
      moveCount = g.moves.length,
      lastMove = g.lastMove,
      playerMoves = g.playerMoves,
      promoted = g._promoted,
      seen = Map.of(g._seen);
  final Position position;
  final int moveCount;
  final Move? lastMove;
  final int playerMoves;
  final bool promoted;
  final Map<String, int> seen;
}
