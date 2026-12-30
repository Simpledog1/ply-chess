import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/habits.dart';
import '../analysis/review.dart' show terminalEval;
import '../audio/sounds.dart';
import '../chess/chess_game.dart';
import '../engine/uci.dart';
import 'blunder_store.dart';
import 'game_context.dart';
import 'move_explainer.dart';
import 'refutation.dart';
import 'remediation.dart';
import 'training_controller.dart' show MoveFeedback;

/// What a search of the position after a move found: the mover's winning
/// chances (percent) and the opponent's best line (UCI, may be empty).
typedef MoveCheck = ({double win, List<String> pv});

/// The check of a move, or null when the search was stopped before it finished.
typedef MoveEvaluator = Future<MoveCheck?> Function(
  String fenAfter,
  Side mover,
);

/// Evaluates positions with the shared engine at the review depth, one line,
/// so the answer is comparable with the stored review.
MoveEvaluator engineEvaluator(UciEngine engine, {int depth = 14}) =>
    (fen, mover) async {
      try {
        final pos = Chess.fromSetup(Setup.parseFen(fen));
        final end = terminalEval(pos);
        if (end != null) return (win: end.winPercentFor(mover), pv: <String>[]);
        final r = await engine.search(fen: fen, turn: pos.turn, depth: depth);
        return r.complete
            ? (win: r.best!.eval.winPercentFor(mover), pv: r.best!.pv)
            : null;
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

/// How a position of the drill ended, for the progress strip.
enum DrillMark { todo, right, helped, missed, skipped, known }

/// A short drill on the player's own positions where a habit fired. Quiet
/// positions have several good moves, so an answer passes when it is the
/// engine's best move or at most [tolerance] win-% points worse and not the
/// habit again. Every result goes to the record it shares with Your blunders.
class HabitDrill extends ChangeNotifier {
  HabitDrill(
    this.items, {
    this.evaluate,
    this.cancelSearch,
    this.blunders,
    this.mistakes = false,
    this.onComplete,
    this.sound,
    this.fetch,
    this.tolerance = habitTolerance,
    this.thinkSeconds = defaultThinkSeconds,
  }) : assert(items.isNotEmpty) {
    _enter();
  }

  final List<HabitPosition> items;

  /// Null when the engine is not free: then only the engine's best move passes.
  final MoveEvaluator? evaluate;

  /// Stops the engine's current search (called when a check is abandoned).
  final VoidCallback? cancelSearch;
  final BlunderStore? blunders;

  /// The positions are mistakes from a game ("Learn from your mistakes"), not
  /// habit positions: they join the player's blunders.
  final bool mistakes;

  /// Called once, when the last position has been answered or skipped.
  final VoidCallback? onComplete;

  /// Plays the answer sounds; silent when null (tests).
  final void Function(Sfx, {Sfx? after})? sound;

  /// Searches the line that punishes a move with no stored line (the game
  /// move of a position saved before lines were kept); null: engine busy.
  final PvFetcher? fetch;
  final double tolerance;

  /// How long rushed positions stay locked; 0 never locks them.
  int thinkSeconds;

  int index = 0;

  /// The position to solve; it never changes within a position, the board
  /// shows [boardPosition].
  late Position position;
  DrillState state = DrillState.asking;

  /// The last answer: passed or not.
  bool passed = false;

  /// Technical details of the last answer (numbers, SAN), for a "details"
  /// line; the player reads [headline] and [reason].
  String? message;

  /// The answer in plain words: a short verdict and one sentence why.
  String? headline, reason;

  /// How the last move went, for the board's colours; [feedbackId] changes
  /// with every answer so animations replay.
  MoveFeedback feedback = MoveFeedback.none;
  int feedbackId = 0;

  /// The move the player just made and the board after it (null when the
  /// board shows [position]: a free retry still marks the squares it tried).
  Position? shown;
  String? shownUci;

  /// What to play on the board after an answer: how a wrong move is punished,
  /// or how a good one could continue. Null when there is no line to show.
  Demo? demo;

  /// Hint: 0 none, 1 the piece, 2 the move.
  int hintLevel = 0;

  /// Positions answered right the first time, answered wrong, and skipped.
  int right = 0, wrong = 0, skipped = 0;

  /// How each position ended so far.
  late final List<DrillMark> outcomes = List.filled(
    items.length,
    DrillMark.todo,
  );

  int _token = 0;
  int _wrongHere = 0;
  bool _retryUsed = false, _hinted = false;
  bool _done = false, _disposed = false;

  HabitPosition get item => items[index];
  bool get finished => _done;
  bool get locked => state == DrillState.locked;
  bool get checking => state == DrillState.checking;
  Side get side => position.turn;
  Position get boardPosition => shown ?? position;

  /// Whether the drill is on its last position.
  bool get isLast => index == items.length - 1;

  /// The engine's move and what it leads to, as a green demo.
  Demo? get best => bestDemo(
    Chess.fromSetup(Setup.parseFen(item.fen)),
    item.bestPv.isNotEmpty ? item.bestPv : [item.bestUci],
  );

  /// The first move of the hint, once the hint has gone far enough.
  Move? get hintMove => hintLevel >= 2 ? Move.parse(item.bestUci) : null;
  Square? get hintFrom => hintLevel >= 1
      ? switch (Move.parse(item.bestUci)) {
          NormalMove m => m.from,
          _ => null,
        }
      : null;

  void _enter() {
    position = Chess.fromSetup(Setup.parseFen(item.fen));
    state = item.thinkFirst && thinkSeconds > 0
        ? DrillState.locked
        : DrillState.asking;
    _clearAnswer();
    _wrongHere = 0;
    _retryUsed = false;
    _hinted = false;
    hintLevel = 0;
  }

  void _clearAnswer() {
    passed = false;
    message = headline = reason = null;
    feedback = MoveFeedback.none;
    shown = null;
    shownUci = null;
    demo = null;
  }

  void _sound(Sfx s, {Sfx? after}) {
    sound?.call(s, after: after);
  }

  /// Ends the "Think first" wait.
  void unlock() {
    if (state != DrillState.locked) return;
    state = DrillState.asking;
    notifyListeners();
  }

  /// A hint: first the piece to move, then the move.
  void hint() {
    if (state != DrillState.asking || hintLevel >= 2) return;
    hintLevel++;
    _hinted = true;
    _sound(Sfx.hint);
    notifyListeners();
  }

  /// Plays the player's [move]. Ignored while locked, checking or answered.
  Future<void> play(NormalMove move) async {
    if (state != DrillState.asking || !position.isLegal(move)) return;
    final uci = standardUci(position, move);
    final san = position.makeSan(move).$2;
    final here = index;
    final habit = item.habit;
    hintLevel = 0;
    if (uci == item.bestUci) {
      final line = parseLine(
        position,
        item.bestPv.isNotEmpty ? item.bestPv : [item.bestUci],
      );
      return _pass(
        move,
        uci,
        'Great move!',
        explainBest(position, line).text,
        item.bestPv.skip(1).toList(),
        null, // the best move says it all
      );
    }
    if (uci == item.playedUci) {
      return _fail(
        move,
        uci,
        repeatedGameMove,
        item.replyPv,
        'That is the move from your game. ${item.comparison}',
      );
    }
    final eval = evaluate;
    if (eval == null) {
      return _fail(
        move,
        uci,
        'Not the best move.',
        const [],
        'Only the engine\'s best move can be checked right now. '
            '${item.comparison}',
      );
    }
    final token = ++_token;
    state = DrillState.checking;
    shown = position.play(move);
    shownUci = uci;
    notifyListeners();
    final after = shown!;
    final check = await eval(after.fen, item.side);
    // A reset, skip or next position since then: the answer is stale.
    if (_disposed || token != _token || here != index) return;
    if (check == null) {
      state = DrillState.asking;
      shown = null;
      shownUci = null;
      message = 'Could not check that move. Try again.';
      return notifyListeners();
    }
    final gap = item.bestWin - check.win;
    if (gap > tolerance) {
      return _fail(
        move,
        uci,
        'Not quite.',
        check.pv,
        '$san gives up ${gap.round()} points against ${item.bestSan}. '
            '${item.comparison}',
      );
    }
    if (habit != null &&
        repeatsHabit(habit, position, item.side, move, item.bestUci)) {
      if (!_retryUsed) {
        _retryUsed = true;
        state = DrillState.asking;
        shown = null;
        feedback = MoveFeedback.retry;
        feedbackId++;
        headline = 'Safe, but it is your habit again.';
        reason =
            'It holds, but ${habit.label.toLowerCase()} is what you came to '
            'fix — try a different idea.';
        message =
            '$san holds, but it is the habit again (${item.label}). '
            'Try another move.';
        _sound(Sfx.hint);
        return notifyListeners();
      }
      return _fail(
        move,
        uci,
        'The habit again.',
        check.pv,
        '$san repeats the habit (${item.label}). ${item.comparison}',
      );
    }
    _pass(
      move,
      uci,
      'Solid choice',
      habit == null
          ? 'About as strong as the engine\'s move.'
          : 'It avoids the habit and keeps the position healthy.',
      check.pv,
      '$san holds: within ${tolerance.round()} points of ${item.bestSan} '
          '(${gap.abs().toStringAsFixed(1)}).',
    );
  }

  void _pass(
    NormalMove move,
    String uci,
    String title,
    String why,
    List<String> followPv,
    String? details,
  ) {
    passed = true;
    headline = title;
    reason = why;
    message = details;
    state = DrillState.answered;
    shown = position.play(move);
    shownUci = uci;
    feedback = isLast ? MoveFeedback.solved : MoveFeedback.correct;
    feedbackId++;
    demo = continuation(shown!, followPv);
    _sound(
      isLast ? Sfx.solved : Sfx.correct,
      after: pieceSound(position, move),
    );
    final first = _wrongHere == 0 && !_hinted;
    outcomes[index] = first ? DrillMark.right : DrillMark.helped;
    if (first) right++;
    // A miss here is saved already.
    if (_wrongHere == 0) _record(clean: first);
    notifyListeners();
  }

  void _fail(
    NormalMove? move,
    String? uci,
    String title,
    List<String> pv,
    String details,
  ) {
    passed = false;
    message = details;
    headline = title;
    state = DrillState.answered;
    feedback = move == null ? MoveFeedback.solution : MoveFeedback.wrong;
    feedbackId++;
    if (move == null) {
      shown = null;
      shownUci = null;
      demo = best;
      reason = demo?.why.text ?? 'This is the engine\'s choice.';
    } else {
      shown = position.play(move);
      shownUci = uci;
      demo = refutationFrom(position, move, pv, habit: item.habit);
      reason =
          (demo?.why ??
                  explainWrongMove(position, move, const [], habit: item.habit))
              .text;
    }
    _sound(Sfx.wrong, after: move == null ? null : pieceSound(position, move));
    outcomes[index] = DrillMark.missed;
    if (_wrongHere++ == 0) {
      wrong++;
      _record(clean: false);
    }
    if (move != null && demo == null && pv.isEmpty && fetch != null) {
      unawaited(_fetchDemo(move, feedbackId));
    }
    notifyListeners();
  }

  /// A late line for [move] (searched, not stored): drops out when the
  /// player has moved on.
  Future<void> _fetchDemo(NormalMove move, int id) async {
    final here = index;
    final d = await findRefutation(
      before: position,
      played: move,
      fetch: fetch,
      habit: item.habit,
      cancel: cancelSearch,
    );
    if (_disposed || d == null || here != index || id != feedbackId) return;
    if (state != DrillState.answered || passed) return;
    demo = d;
    reason = d.why.text;
    notifyListeners();
  }

  /// How the game move is punished: from the stored review, else a search.
  /// Null when there is no line to show.
  Future<Demo?> gameMoveDemo() => findRefutation(
    before: position,
    played: Move.parse(item.playedUci)!,
    knownPv: item.replyPv,
    fetch: fetch,
    habit: item.habit,
    cancel: cancelSearch,
  );

  /// Shows the engine's answer: the position counts as missed.
  void giveUp() {
    if (state != DrillState.asking && state != DrillState.checking) return;
    _abandonCheck();
    _fail(null, null, 'Here is a better move.', const [], item.comparison);
  }

  void _record({required bool clean}) => mistakes
      ? blunders?.addMistake(item, clean: clean)
      : blunders?.addHabit(item, clean: clean);

  /// How many were set aside with "I know this" instead of answered.
  int known = 0;

  /// Whether "I know this" can be kept for this position.
  bool get canRetire => blunders != null && item.prevFen != null;

  /// "I know this": the position is not asked again, here or in Your
  /// blunders, and the drill goes on. Returns what undoes it.
  Future<void> Function()? know() {
    final undo = blunders?.retire(item, mistake: mistakes);
    if (undo == null) return null;
    if (outcomes[index] == DrillMark.todo) {
      outcomes[index] = DrillMark.known;
      known++;
    }
    next();
    return undo;
  }

  /// Back to the start of this position, dropping any check in progress.
  void reset() {
    if (state == DrillState.answered) return;
    _abandonCheck();
    position = Chess.fromSetup(Setup.parseFen(item.fen));
    state = DrillState.asking;
    _clearAnswer();
    notifyListeners();
  }

  /// After a miss: the same position again. It stays counted as missed.
  void tryAgain() {
    if (state != DrillState.answered || passed) return;
    position = Chess.fromSetup(Setup.parseFen(item.fen));
    state = DrillState.asking;
    _clearAnswer();
    notifyListeners();
  }

  /// Leaves this position unanswered (it is not counted as failed).
  void skip() {
    if (state != DrillState.answered) {
      skipped++;
      outcomes[index] = DrillMark.skipped;
    }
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
