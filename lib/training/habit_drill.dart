import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/habits.dart';
import '../analysis/review.dart' show terminalEval;
import '../chess/chess_game.dart';
import '../engine/uci.dart';
import 'blunder_store.dart';
import 'remediation.dart';

/// The mover's winning chances (percent) after a move, or null when the
/// search was stopped before it finished.
typedef MoveEvaluator = Future<double?> Function(String fenAfter, Side mover);

/// Evaluates positions with the shared engine at the review depth, one line,
/// so the answer is comparable with the stored review.
MoveEvaluator engineEvaluator(UciEngine engine, {int depth = 14}) =>
    (fen, mover) async {
      try {
        final pos = Chess.fromSetup(Setup.parseFen(fen));
        final end = terminalEval(pos);
        if (end != null) return end.winPercentFor(mover);
        final r = await engine.search(fen: fen, turn: pos.turn, depth: depth);
        return r.complete ? r.best!.eval.winPercentFor(mover) : null;
      } on Object {
        return null;
      }
    };

enum DrillState {
  /// The "Think first" lock: the board is still locked.
  locked,

  /// Waiting for the player's move.
  asking,

  /// The engine is checking an answer.
  checking,

  /// Answered; [HabitDrill.passed] says how.
  answered,
}

/// A short drill on the player's own positions where a habit fired. Quiet
/// positions have several good moves, so an answer passes when it is the
/// engine's best move or at most [tolerance] win-% points worse and not the
/// habit again. Failed positions go to the blunder queue.
class HabitDrill extends ChangeNotifier {
  HabitDrill(
    this.items, {
    this.evaluate,
    this.cancelSearch,
    this.blunders,
    this.onComplete,
    this.tolerance = habitTolerance,
  }) : assert(items.isNotEmpty) {
    _enter();
  }

  final List<HabitPosition> items;

  /// Null when the engine is not free: then only the engine's best move passes.
  final MoveEvaluator? evaluate;

  /// Stops the engine's current search (called when a check is abandoned).
  final VoidCallback? cancelSearch;
  final BlunderStore? blunders;

  /// Called once, when the last position has been answered or skipped.
  final VoidCallback? onComplete;
  final double tolerance;

  int index = 0;
  late Position position;
  DrillState state = DrillState.asking;

  /// The last answer: passed or not, and what to tell the player.
  bool passed = false;
  String? message;

  /// Positions answered right the first time, answered wrong, and skipped.
  int right = 0, wrong = 0, skipped = 0;

  int _token = 0;
  int _wrongHere = 0;
  bool _retryUsed = false;
  bool _done = false, _disposed = false;

  HabitPosition get item => items[index];
  bool get finished => _done;
  bool get locked => state == DrillState.locked;
  bool get checking => state == DrillState.checking;
  Side get side => position.turn;

  /// Whether the drill is on its last position.
  bool get isLast => index == items.length - 1;

  void _enter() {
    position = Chess.fromSetup(Setup.parseFen(item.fen));
    state = item.thinkFirst ? DrillState.locked : DrillState.asking;
    passed = false;
    message = null;
    _wrongHere = 0;
    _retryUsed = false;
  }

  /// Ends the "Think first" wait (it ran out, or the player skipped it).
  void unlock() {
    if (state != DrillState.locked) return;
    state = DrillState.asking;
    notifyListeners();
  }

  /// Plays the player's [move]. Ignored while locked, checking or answered.
  Future<void> play(NormalMove move) async {
    if (state != DrillState.asking || !position.isLegal(move)) return;
    final uci = standardUci(position, move);
    final san = position.makeSan(move).$2;
    final here = index;
    if (uci == item.bestUci) {
      return _pass('$san is Stockfish\'s choice.');
    }
    if (uci == item.playedUci) {
      return _fail('That is the move from your game. ${item.comparison}');
    }
    final eval = evaluate;
    if (eval == null) {
      return _fail(
        'Only the engine\'s best move can be checked right now. '
        '${item.comparison}',
      );
    }
    final token = ++_token;
    state = DrillState.checking;
    notifyListeners();
    final after = position.play(move);
    final win = await eval(after.fen, item.side);
    // A reset, skip or next position since then: the answer is stale.
    if (_disposed || token != _token || here != index) return;
    if (win == null) {
      state = DrillState.asking;
      message = 'Could not check that move. Try again.';
      return notifyListeners();
    }
    final gap = item.bestWin - win;
    if (gap > tolerance) {
      return _fail(
        '$san gives up ${gap.round()} points against ${item.bestSan}. '
        '${item.comparison}',
      );
    }
    final habit = item.habit;
    if (habit != null &&
        repeatsHabit(habit, position, item.side, move, item.bestUci)) {
      if (!_retryUsed) {
        _retryUsed = true;
        state = DrillState.asking;
        message =
            '$san holds, but it is the habit again (${item.label}). '
            'Try another move.';
        return notifyListeners();
      }
      return _fail(
        '$san repeats the habit (${item.label}). ${item.comparison}',
      );
    }
    _pass(
      '$san holds: within ${tolerance.round()} points of ${item.bestSan} '
      '(${gap.abs().toStringAsFixed(1)}).',
    );
  }

  void _pass(String text) {
    passed = true;
    message = text;
    state = DrillState.answered;
    if (_wrongHere == 0) right++;
    blunders?.record(_blunderId, firstTry: _wrongHere == 0);
    notifyListeners();
  }

  void _fail(String text) {
    passed = false;
    message = text;
    state = DrillState.answered;
    _wrongHere++;
    wrong++;
    blunders?.addHabit(item);
    notifyListeners();
  }

  String get _blunderId => item.blunderId;

  /// Back to the start of this position, dropping any check in progress.
  void reset() {
    if (state == DrillState.answered) return;
    _abandonCheck();
    position = Chess.fromSetup(Setup.parseFen(item.fen));
    state = DrillState.asking;
    message = null;
    notifyListeners();
  }

  /// Leaves this position unanswered (it is not counted as failed).
  void skip() {
    if (state != DrillState.answered) skipped++;
    next();
  }

  /// Moves to the next position, or finishes after the last.
  void next() {
    _abandonCheck();
    if (isLast) {
      if (!_done) {
        _done = true;
        onComplete?.call();
      }
      return notifyListeners();
    }
    index++;
    _enter();
    notifyListeners();
  }

  void _abandonCheck() {
    if (state == DrillState.checking) cancelSearch?.call();
    _token++;
  }

  @override
  void dispose() {
    _disposed = true;
    _abandonCheck();
    super.dispose();
  }
}
