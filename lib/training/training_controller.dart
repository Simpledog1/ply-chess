import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Move, NormalMove, Position;
import 'package:flutter/foundation.dart';

import '../audio/sound_service.dart';
import '../audio/sounds.dart';
import '../chess/move_speed.dart';
import '../online/online_games.dart';
import 'blunder_store.dart';
import 'game_context.dart';
import 'custom_collection.dart';
import 'leech.dart';
import 'puzzle.dart';
import 'puzzle_catalogue.dart';
import 'puzzle_solver.dart';
import 'refutation.dart';
import 'remediation.dart' show OpeningFocus;
import 'recommender.dart';
import 'training_stats.dart';
import 'training_store.dart';
import 'weakness_themes.dart';

enum SessionKind { calibration, collection, blunder, quickFix, leech }

/// The puzzle on the board right now.
class PuzzleSession {
  PuzzleSession(this.kind, this.solver, this.number, this.total)
    : startedAt = DateTime.now(),
      clock = Stopwatch()..start();

  final SessionKind kind;
  final PuzzleSolver solver;

  /// 1-based position in the cycle (or calibration) and its length.
  final int number;
  final int total;

  /// Whether this is the last puzzle of a Woodpecker cycle.
  bool get endsCycle => kind == SessionKind.collection && number == total;

  /// The end of the cycle has been heard.
  bool cycleHeard = false;
  final DateTime startedAt;
  final Stopwatch clock;

  /// The latest feedback line ("Correct", "Incorrect move", a hint...).
  String? message;
  PuzzleHint? hint;

  /// How the last move went, for the board's colours and animation.
  /// [feedbackId] changes with every move, so animations replay.
  MoveFeedback feedback = MoveFeedback.none;
  int feedbackId = 0;

  /// What the board shows instead of the solver's position for a moment:
  /// a wrong move before it is taken back, or a step of the solution.
  Position? shownPosition;
  String? shownMove;

  /// Arrow for the next solution move while the solution is replayed.
  String? solutionArrow;

  /// Feedback is playing: board and buttons ignore input until it ends.
  bool busy = false;

  /// The demo on the board: how the wrong move is punished, or the better
  /// move. While it plays or holds its last frame the board takes every
  /// click as "back to my turn".
  DemoPlayer? demo;

  /// The engine is looking for the line to demonstrate.
  bool searching = false;

  /// Changes with every demo, so a late search answer is dropped.
  int demoToken = 0;

  /// The last wrong move (position before it, the move, its UCI), for "Why?".
  (Position, Move, String, String?)? lastWrong;

  /// The player's game this position is from (own blunders only), whether
  /// their move is drawn on the board, and how many half-moves the board is
  /// back from the puzzle.
  GameContext? game;
  bool showGameMove = false;
  int peek = 0;

  /// The demo is about the game move, after the puzzle is over: nothing
  /// follows it.
  bool gameDemo = false;

  /// The wrong move just made is the one from the game.
  bool repeated = false;

  /// The recorded attempt once the puzzle is over.
  Attempt? result;

  Puzzle get puzzle => solver.puzzle;
  bool get over => result != null;
  Position get boardPosition =>
      shownPosition ?? (peek > 0 ? game!.steps[peek].$1 : solver.position);
  String? get boardMove =>
      shownMove ?? (peek > 0 ? game!.steps[peek].$2 : solver.lastMove);
}

enum MoveFeedback {
  none,

  /// The player's move was right; the reply follows.
  correct,

  /// The player's move was wrong (shown, then taken back or answered).
  wrong,

  /// The puzzle is solved.
  solved,

  /// The solution is being shown.
  solution,

  /// A fine move that repeats a habit (Habit Drill): try another.
  retry,
}

/// Progress of a puzzle download.
class DownloadProgress {
  const DownloadProgress(this.fetched, this.wanted);
  final int fetched, wanted;
}

/// The pages of the Training section, in menu order.
enum TrainingPage {
  puzzles('Puzzles'),
  blunders('Your blunders'),
  openings('Opening trainer'),
  endgames('Endgame drills');

  const TrainingPage(this.label);
  final String label;
}

/// Glue between the training screens and the catalogue, store, solver and
/// recommender. The rules themselves live in those files.
class TrainingController extends ChangeNotifier {
  TrainingController({
    required this.catalogue,
    required this.store,
    HttpGet? httpGet,
    this.config = const RecommenderConfig(),
    this.replyDelay = const Duration(milliseconds: 450),
    this.wrongDelay = const Duration(milliseconds: 900),
    this.stepDelay = const Duration(milliseconds: 700),
    this.sound,
    this.blunders,
    this.contextOf,
    this.refute,
    this.cancelSearch,
    this.demonstrate = _always,
    this.holdBeforeSolution = const Duration(milliseconds: 1200),
  }) : _get = httpGet ?? defaultHttpGet {
    store.addListener(notifyListeners);
    catalogue.addListener(notifyListeners);
  }

  final PuzzleCatalogue catalogue;
  final TrainingStore store;
  final RecommenderConfig config;

  /// Pause before the opponent's reply, how long a wrong move stays on the
  /// board, and the pace of a replayed solution.
  final Duration replyDelay;
  final Duration wrongDelay;
  final Duration stepDelay;
  final HttpGet _get;

  /// The engine's line after a wrong move; null without an engine (tests),
  /// then wrong moves are only marked, as before.
  final PvFetcher? refute;

  /// Stops the engine's search when a refutation takes too long.
  final VoidCallback? cancelSearch;

  /// Whether a wrong move is demonstrated by itself (Settings); when not,
  /// "Why?" shows it on request.
  final bool Function() demonstrate;

  /// How long the board holds the end of a refutation before the solution
  /// is replayed (reveal mode).
  final Duration holdBeforeSolution;

  static bool _always() => true;

  /// The system asks for reduced motion: demos show their last frame at once.
  /// Set by the screen that shows the puzzle.
  bool reducedMotion = false;

  /// The Training page on screen.
  final page = ValueNotifier(TrainingPage.puzzles);

  /// What a link from Insights asks the trainers to start on, and a counter
  /// that changes with each such link so the trainer starts afresh.
  OpeningFocus? openingFocus;
  String? endgameDrill;
  int linkSerial = 0;

  PuzzleSession? session;
  Timer? _reply;

  /// Runs [f] for session [s] after [d], unless the puzzle changed.
  void _later(PuzzleSession s, Duration d, VoidCallback f) {
    _reply?.cancel();
    _reply = Timer(paced(d), () {
      if (!identical(session, s)) return;
      f();
      notifyListeners();
    });
  }

  /// Positions from the player's own games; absent in some tests.
  final BlunderStore? blunders;

  /// Finds the game a blunder comes from; null in most tests.
  final GameContext? Function(Blunder b)? contextOf;

  /// Silent when null (tests).
  final SoundService? sound;

  void _sound(Sfx s, {Sfx? after}) => unawaited(sound?.play(s, after: after));

  TrainingProfile? get profile => store.profile;
  TrainingCollection? get active => store.active;

  /// Every collection still being worked on, oldest first.
  List<TrainingCollection> get openCollections => store.openCollections;

  /// Switches to the open collection [id]. The puzzle on screen is closed
  /// (it stays unrecorded, as when pausing); each collection keeps its own
  /// place.
  Future<void> selectCollection(String id) async {
    if (active?.id == id) return;
    closeSession();
    await store.select(id);
  }

  late final TrainingStats stats = TrainingStats(store, blunders);

  /// Recurring weaknesses in the player's games, the clearest first. Set by
  /// Insights; new collections aim at them too.
  List<String> gameWeaknesses = const [];

  // --- profile and calibration ---------------------------------------------

  Future<void> createProfile({
    required RatingSource source,
    int? rating,
    int size = 100,
    WrongMoveBehavior wrongMove = WrongMoveBehavior.retry,
    bool hints = true,
  }) async {
    final (est, dev) = initialEstimate(source, rating);
    await store.saveProfile(
      TrainingProfile(
        ratingSource: source,
        chessRating: rating,
        estimate: est,
        deviation: dev,
        preferredSize: size,
        wrongMove: wrongMove,
        hintsEnabled: hints,
      ),
    );
  }

  Future<void> updatePreferences({
    int? size,
    WrongMoveBehavior? wrongMove,
    bool? hints,
  }) async {
    final p = profile!;
    if (size != null) p.preferredSize = size;
    if (wrongMove != null) p.wrongMove = wrongMove;
    if (hints != null) p.hintsEnabled = hints;
    await store.saveProfile(p);
  }

  /// Skips calibration; the estimate stays at its starting value.
  Future<void> skipCalibration() async {
    final p = profile!..calibrated = true;
    await store.saveProfile(p);
  }

  /// Starts (or continues) calibration with the next adaptive puzzle.
  /// Returns false when calibration is complete.
  bool nextCalibration() {
    final p = profile!;
    if (p.calibration.length >= config.calibrationLength) return false;
    final puzzle = nextCalibrationPuzzle(
      catalogue.mix,
      p.estimate,
      p.calibration,
    );
    if (puzzle == null) return false;
    _open(
      SessionKind.calibration,
      puzzle,
      p.calibration.length + 1,
      config.calibrationLength,
    );
    return true;
  }

  // --- collections ---------------------------------------------------------

  /// The difficulty change suggested by the last finished collection.
  ({int delta, String reason}) get nextAdjustment {
    for (final c in store.collections.reversed) {
      if (c.status != CollectionStatus.completed) continue;
      return difficultyChange(
        AttemptSummary(c.cycle(1)!.attempts),
        config: config,
      );
    }
    return (
      delta: 0,
      reason: profile?.calibration.isNotEmpty ?? false
          ? 'Matched to your calibration results.'
          : 'Matched to your rating; kiv adjusts as you train.',
    );
  }

  /// Mixed sets draw from the everyday puzzles, and reach into the genre pack
  /// only when those cannot fill the set.
  Object _mixed(Object Function(Iterable<Puzzle> pool) build) {
    final plan = build(catalogue.mix);
    return plan is Shortage ? build(catalogue.all) : plan;
  }

  /// Plans a collection: a [CollectionPlan] or a [Shortage].
  Object planCollection(int size, {bool allowReuse = false, int? seed}) {
    final adj = nextAdjustment;
    final weak = themesToTrain(
      stats.firstExposures,
      gameWeaknesses,
      config: config,
    );
    final s = seed ?? DateTime.now().millisecondsSinceEpoch;
    return _mixed(
      (pool) => buildCollection(
        catalogue: pool,
        size: size,
        estimate: profile!.estimate + adj.delta,
        weak: weak,
        exclude: store.usedPuzzleIds,
        allowReuse: allowReuse,
        seed: s,
        config: config,
      ),
    );
  }

  /// Plans a collection from the player's own [criteria]: a
  /// [CollectionPlan] or a [Shortage].
  Object planCustom(CustomCriteria criteria, {int? seed}) {
    final s = seed ?? DateTime.now().millisecondsSinceEpoch;
    Object build(Iterable<Puzzle> pool) => buildCustomCollection(
      catalogue: pool,
      criteria: criteria,
      used: store.usedPuzzleIds,
      seed: s,
    );
    return criteria.themes.isEmpty ? _mixed(build) : build(catalogue.all);
  }

  /// Plans a collection of the player's [themes] at their level. Where the
  /// level has too few, the rating range widens (see [buildWidenedCollection]).
  Object planThemes(
    Set<String> themes, {
    required int size,
    bool allowReuse = false,
    int? seed,
  }) => buildWidenedCollection(
    catalogue: catalogue.all,
    criteria: criteriaForThemes(
      themes,
      profile!.estimate,
      size: size,
    ).copyWith(allowReuse: allowReuse),
    used: store.usedPuzzleIds,
    seed: seed ?? DateTime.now().millisecondsSinceEpoch,
  );

  /// How many puzzles fit [criteria] right now (for a live preview).
  int countMatching(CustomCriteria criteria) =>
      matchingPuzzles(catalogue.all, criteria, store.usedPuzzleIds).length;

  /// Saves [plan] as the new collection and starts its first cycle.
  /// [reason] replaces the automatic explanation (custom collections).
  Future<TrainingCollection> createCollection(
    CollectionPlan plan, {
    String? reason,
  }) async {
    final number = store.collections.length + 1;
    final seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    final c = TrainingCollection(
      id: 'c$number-$seed',
      number: number,
      puzzles: plan.puzzles,
      targetRating: plan.center,
      meta: plan.toMeta(reason ?? nextAdjustment.reason),
      cycles: [
        TrainingCycle(
          number: 1,
          seed: seed,
          order: cycleOrder(plan.puzzles, seed),
        ),
      ],
    );
    await store.addCollection(c);
    return c;
  }

  /// Starts the next cycle of the active collection in a fresh order.
  Future<void> startNextCycle() async {
    final c = active!;
    final seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
    await store.startCycle(c, cycleOrder(c.puzzles, seed), seed);
  }

  Future<void> abandonActive() async {
    closeSession();
    await store.abandon(active!);
  }

  /// Opens the next puzzle of the active cycle. False when the cycle (or
  /// collection) has nothing left to play.
  bool nextInCycle() {
    final c = active;
    final cycle = c?.currentCycle;
    final id = cycle?.nextPuzzleId;
    if (c == null || cycle == null || id == null) return false;
    _open(SessionKind.collection, c.puzzle(id)!, cycle.done + 1, c.size);
    return true;
  }

  // --- your own blunders ----------------------------------------------------

  List<Blunder> _run = const [];
  int _runAt = 0;

  /// Practises what is left of today's queue, or the next positions after it
  /// ([more]); false when there are none.
  bool startBlunders({bool more = false}) {
    _run = (more ? blunders?.more : blunders?.today) ?? const [];
    _runAt = 0;
    return nextBlunder();
  }

  /// The next position of this run; false when the run is over.
  bool nextBlunder() {
    if (_runAt >= _run.length) return false;
    final b = _run[_runAt++];
    _open(SessionKind.blunder, b.puzzle, _runAt, _run.length);
    session!.game = contextOf?.call(b);
    return true;
  }

  /// "I know this": the blunder on the board is not asked again, here or in
  /// the habit drills, and the run goes on. Returns what undoes it.
  Future<void> Function()? knowBlunder() {
    final s = session;
    if (s?.kind != SessionKind.blunder) return null;
    final undo = blunders?.retireId(s!.puzzle.id);
    closeSession();
    nextBlunder();
    return undo;
  }

  /// Draws the move from the game on the board, or takes it off.
  void toggleGameMove() {
    final s = session;
    if (s?.game == null || s!.over) return;
    s.showGameMove = !s.showGameMove;
    notifyListeners();
  }

  /// Shows the board [halfMoves] before the puzzle; 0 is the puzzle again.
  void peek(int halfMoves) {
    final s = session, g = s?.game;
    if (s == null || g == null || s.over || s.busy) return;
    s.peek = halfMoves.clamp(0, g.canGoBack);
    s.hint = null;
    s.feedback = MoveFeedback.none;
    notifyListeners();
  }

  /// After the puzzle: plays how the move from the game is punished.
  Future<void> whyGameMove() async {
    final s = session, g = s?.game;
    if (s == null || g == null || !s.over || s.busy) return;
    final before = g.steps.first.$1;
    final played = Move.parse(g.playedUci)!;
    _dropDemo(s);
    final token = ++s.demoToken;
    s
      ..busy = true
      ..searching = true
      ..gameDemo = true
      ..feedbackId += 1
      ..feedback = MoveFeedback.wrong
      ..message = 'Looking at ${g.playedSan}…'
      ..shownPosition = before.play(played)
      ..shownMove = g.playedUci;
    notifyListeners();
    final d = await findRefutation(
      before: before,
      played: played,
      knownPv: g.replyPv,
      fetch: refute,
      cancel: cancelSearch,
    );
    if (!identical(session, s) || s.demoToken != token) return;
    s.searching = false;
    if (d == null) {
      s
        ..gameDemo = false
        ..message = 'No line to show right now. Try again in a moment.';
      _takeBack(s);
    } else {
      s.message = '${g.playedSan}: ${d.why.text}';
      _play(s, d, token);
    }
    notifyListeners();
  }

  // --- quick fix -------------------------------------------------------------

  List<Puzzle> _quick = const [];
  int _quickAt = 0;

  /// Practises [puzzles] picked for a habit. A side run: it never touches the
  /// active collection, the rating estimate or any cycle, so a Woodpecker
  /// collection carries on exactly where it was. False when there are none.
  bool startQuickFix(List<Puzzle> puzzles) {
    _quick = List.of(puzzles);
    _quickAt = 0;
    return nextQuickFix();
  }

  /// The next puzzle of the quick fix; false when it is over.
  bool nextQuickFix() {
    if (_quickAt >= _quick.length) return false;
    final p = _quick[_quickAt++];
    _open(SessionKind.quickFix, p, _quickAt, _quick.length);
    return true;
  }

  // --- leech drill -----------------------------------------------------------

  LeechRun? _leech;
  TrainingCollection? _leechOf;

  /// Leeches of the current run still to clear (0 when no run).
  int get leechRemaining {
    final run = _leech;
    return run == null ? 0 : run.total - run.cleared.length;
  }

  /// Drills the puzzles of [c] missed in two cycles, each until solved first
  /// try twice in a row. A side run like the quick fix: it adds no attempt
  /// and leaves cycles and the rating estimate alone; only the leeches it
  /// clears are remembered. False when [c] has none.
  bool startLeechRun(TrainingCollection c) {
    final puzzles = leeches(c);
    if (puzzles.isEmpty) return false;
    _leech = LeechRun(puzzles);
    _leechOf = c;
    return nextLeech();
  }

  /// The next puzzle of the drill; false when every leech is cleared.
  bool nextLeech() {
    final run = _leech;
    final p = run?.current;
    if (run == null || p == null) return false;
    _open(SessionKind.leech, p, run.cleared.length + 1, run.total);
    return true;
  }

  // --- solving ---------------------------------------------------------------

  void _open(SessionKind kind, Puzzle p, int number, int total) {
    _reply?.cancel();
    _dropDemo(session);
    session = PuzzleSession(
      kind,
      PuzzleSolver(p, behavior: profile?.wrongMove ?? WrongMoveBehavior.retry),
      number,
      total,
    );
    notifyListeners();
  }

  void closeSession() {
    _reply?.cancel();
    _dropDemo(session);
    session = null;
    notifyListeners();
  }

  /// A move from the board (tap or drag). Every move gets feedback:
  /// a correct one is marked and answered; a wrong one stays on the board
  /// for [wrongDelay] marked as wrong, then is taken back (Retry) or
  /// followed by the solution (Reveal). Input is ignored meanwhile.
  MoveVerdict play(Move move) {
    final s = session;
    if (s == null || s.over || s.busy || s.peek > 0) {
      return MoveVerdict.ignored;
    }
    final before = s.solver.position;
    final i = s.solver.index;
    final expectedUci = i < s.puzzle.moves.length ? s.puzzle.moves[i] : null;
    final v = s.solver.play(move);
    if (v == MoveVerdict.ignored) return v;
    s.hint = null;
    s.solutionArrow = null;
    s.feedbackId++;
    switch (v) {
      case MoveVerdict.correct:
        s.feedback = MoveFeedback.correct;
        s.message = 'Correct! Keep going.';
        s.busy = true;
        _sound(Sfx.correct, after: pieceSound(before, move));
        _later(s, replyDelay, () {
          final before = s.solver.position;
          final replyMove = Move.parse(s.puzzle.moves[s.solver.index])!;
          s.solver.reply();
          _sound(moveSound(before, replyMove));
          s.feedback = MoveFeedback.none;
          s.busy = false;
        });
      case MoveVerdict.solved:
        s.feedback = MoveFeedback.solved;
        s.message = s.solver.firstTryCorrect
            ? 'Puzzle solved!'
            : 'Puzzle solved (with help).';
        s.cycleHeard = s.endsCycle;
        _sound(
          s.endsCycle ? Sfx.cycle : Sfx.solved,
          after: pieceSound(before, move),
        );
        _finish(s);
      case MoveVerdict.wrong:
        _showWrong(s, before, move, expectedUci);
        s.message = s.repeated
            ? repeatedGameMove
            : 'Incorrect move. Try again.';
        if (refute != null && demonstrate()) {
          _demonstrate(s);
        } else {
          _later(s, wrongDelay, () => _takeBack(s));
        }
      case MoveVerdict.revealed:
        _showWrong(s, before, move, expectedUci);
        s.message = s.repeated
            ? 'That\'s what you played in the game. Here is the solution.'
            : 'Incorrect move. Here is the solution.';
        _finish(s);
        if (refute != null && demonstrate()) {
          _demonstrate(s);
        } else {
          _later(s, wrongDelay, () => _replaySolution(s, 0));
        }
      case MoveVerdict.ignored:
        break;
    }
    notifyListeners();
    return v;
  }

  /// Puts the wrong [move] on the board for a moment, marked as wrong.
  void _showWrong(
    PuzzleSession s,
    Position before,
    Move move,
    String? expectedUci,
  ) {
    s.feedback = MoveFeedback.wrong;
    s.shownPosition = before.play(move);
    s.shownMove = s.solver.tried.last;
    s.lastWrong = (before, move, s.solver.tried.last, expectedUci);
    s.repeated =
        s.kind == SessionKind.blunder &&
        s.solver.index == 1 &&
        before.makeSan(move).$2 == blunders?.byId(s.puzzle.id)?.played;
    s.busy = true;
    _sound(Sfx.wrong, after: pieceSound(before, move));
  }

  void _takeBack(PuzzleSession s) {
    s.shownPosition = null;
    s.shownMove = null;
    s.busy = false;
  }

  /// Stops [s]'s demo, if any, and puts it away.
  void _dropDemo(PuzzleSession? s) {
    s?.demoToken++;
    s?.demo?.cancel();
    s?.demo = null;
    s?.searching = false;
  }

  /// Finds how the last wrong move is punished and plays it on the board,
  /// keeping the red move there meanwhile. Without a line (engine busy or
  /// too slow) it falls back to the plain red move.
  void _demonstrate(PuzzleSession s) {
    final (before, move, uci, expectedUci) = s.lastWrong!;
    final token = ++s.demoToken;
    s.busy = true;
    s.searching = true;
    s.shownPosition = before.play(move);
    s.shownMove = uci;
    final expected = expectedUci == null ? null : Move.parse(expectedUci);
    // The tactic's target is the piece the right move captures, if it does.
    final target =
        expected is NormalMove && before.board.pieceAt(expected.to) != null
        ? expected.to
        : null;
    unawaited(
      findRefutation(
        before: before,
        played: move,
        fetch: refute,
        escapeTarget: target,
        cancel: cancelSearch,
      ).then((d) {
        if (!identical(session, s) || s.demoToken != token) return;
        s.searching = false;
        if (d == null) {
          _later(
            s,
            const Duration(milliseconds: 500),
            () => s.over ? _replaySolution(s, 0) : _takeBack(s),
          );
        } else {
          s.message = s.over
              ? '${d.why.text} Here is the solution.'
              : s.repeated
              ? '$repeatedGameMove ${d.why.text}'
              : d.why.text;
          _play(s, d, token);
        }
        notifyListeners();
      }),
    );
  }

  /// Puts [d] on the board. In reveal mode (the puzzle is over) the solution
  /// follows after a short hold on the last frame.
  void _play(PuzzleSession s, Demo d, int token) {
    s.demo = DemoPlayer(d, sound: _sound, instant: reducedMotion);
    var held = false;
    s.demo!.addListener(() {
      final p = s.demo;
      if (p == null || s.demoToken != token || !identical(session, s)) return;
      if (s.over && !s.gameDemo && p.done && !held) {
        held = true;
        _later(s, holdBeforeSolution, () {
          _dropDemo(s);
          _replaySolution(s, 0);
        });
      }
      notifyListeners();
    });
    s.demo!.play();
  }

  /// "Why?": demonstrates the last wrong move (when it is not done by itself).
  void why() {
    final s = session;
    if (s == null || refute == null || s.busy || s.lastWrong == null) return;
    s.message = 'Incorrect move. Looking at why…';
    _demonstrate(s);
    notifyListeners();
  }

  /// Plays the demo again from its first move.
  void replayDemo() {
    final s = session;
    if (s?.demo == null) return;
    s!.demo!.play();
    notifyListeners();
  }

  /// Ends the demo and goes back to the player's turn (or, once the puzzle
  /// is over, on to the solution). Click, Esc, Space and Try again land here.
  void rewind() {
    final s = session;
    if (s == null || (s.demo == null && !s.searching)) return;
    _dropDemo(s);
    _reply?.cancel();
    if (s.gameDemo) {
      s.gameDemo = false;
      _takeBack(s);
    } else if (s.over) {
      _replaySolution(s, 0);
    } else {
      _takeBack(s);
    }
    notifyListeners();
  }

  /// Shows the right move and what follows as a green demo. It costs
  /// first-try credit, like the last hint.
  void showBestDemo() {
    final s = session;
    if (s == null || s.over || s.solver.replyPending) return;
    final d = bestDemo(
      s.solver.position,
      s.puzzle.moves.skip(s.solver.index).toList(),
    );
    if (d == null) return;
    _dropDemo(s);
    _reply?.cancel();
    s.solver.hintLevel = 3;
    s.busy = true;
    s.shownPosition = null;
    s.message = d.why.text;
    _play(s, d, ++s.demoToken);
    notifyListeners();
  }

  /// Replays the shown solution move by move from where it started, with
  /// an arrow before each move.
  void _replaySolution(PuzzleSession s, int i) {
    final steps = s.solver.revealSteps;
    s.feedback = MoveFeedback.solution;
    if (i == 0) {
      s.shownPosition = s.solver.revealFrom;
      s.shownMove = null;
      s.message = 'The solution: ${formatSolution(s.puzzle)}';
    }
    if (i >= steps.length) {
      s.shownPosition = null;
      s.shownMove = null;
      s.solutionArrow = null;
      s.busy = false;
      _endCycle(s);
      return;
    }
    s.busy = true;
    s.solutionArrow = steps[i].$2;
    _later(s, stepDelay, () {
      _sound(moveSound(s.shownPosition!, Move.parse(steps[i].$2)!));
      s.shownPosition = steps[i].$1;
      s.shownMove = steps[i].$2;
      s.solutionArrow = null;
      _later(s, stepDelay, () => _replaySolution(s, i + 1));
    });
  }

  void hint() {
    final s = session;
    if (s == null || s.over || s.busy || !(profile?.hintsEnabled ?? true)) {
      return;
    }
    s.peek = 0;
    s.hint = s.solver.hint();
    s.message = s.hint!.text;
    _sound(Sfx.hint);
    notifyListeners();
  }

  void resetPuzzle() {
    final s = session;
    if (s == null || s.over || s.busy) return;
    _reply?.cancel();
    _dropDemo(s);
    s.peek = 0;
    s.solver.reset();
    s.hint = null;
    s.feedback = MoveFeedback.none;
    s.message = 'Back to the start position.';
    notifyListeners();
  }

  /// Gives up: the solution is shown and the puzzle counts as failed.
  void showSolution() {
    final s = session;
    if (s == null || s.over || s.busy) return;
    _reply?.cancel();
    _dropDemo(s);
    s.solver.showSolution();
    _finish(s);
    _replaySolution(s, 0);
    notifyListeners();
  }

  /// Skips the puzzle: recorded as abandoned (never as solved).
  void skip() {
    final s = session;
    if (s == null || s.over || s.busy) return;
    _reply?.cancel();
    s.message = 'Skipped.';
    _finish(s, skipped: true);
    _endCycle(s);
    notifyListeners();
  }

  /// Sounds the end of a cycle whose last puzzle was not solved: that is
  /// heard once, after the solution has been shown.
  void _endCycle(PuzzleSession s) {
    if (!s.endsCycle || s.cycleHeard) return;
    s.cycleHeard = true;
    _sound(Sfx.cycle);
  }

  void _finish(PuzzleSession s, {bool skipped = false}) {
    s.peek = 0;
    s.clock.stop();
    final sol = s.solver;
    final a = Attempt(
      puzzleId: s.puzzle.id,
      rating: s.puzzle.rating,
      themes: s.puzzle.themes,
      startedAt: s.startedAt,
      completedAt: DateTime.now(),
      elapsedMs: s.clock.elapsedMilliseconds,
      solved: sol.solved,
      firstTryCorrect: sol.firstTryCorrect,
      wrongMoves: sol.wrongMoves,
      hintLevel: sol.hintLevel,
      skipped: skipped,
      tried: List.of(sol.tried),
    );
    s.result = a;
    unawaited(_record(s.kind, a));
  }

  Future<void> _record(SessionKind kind, Attempt a) async {
    // A quick fix leaves no trace in the training data.
    if (kind == SessionKind.quickFix) return;
    // The leech drill only remembers which leeches it cleared.
    if (kind == SessionKind.leech) {
      final run = _leech, col = _leechOf;
      if (run == null || col == null) return;
      final before = run.cleared.length;
      run.record(a.firstTryCorrect);
      if (run.cleared.length > before) {
        await store.markLeechCleared(col, [a.puzzleId]);
      }
      return;
    }
    // Own blunders have their own schedule and need no training profile.
    if (kind == SessionKind.blunder) {
      await blunders?.record(
        a.puzzleId,
        firstTry: a.firstTryCorrect,
        attempt: a,
      );
      return;
    }
    final p = profile!;
    if (kind == SessionKind.calibration) {
      p.calibration.add(a);
      final (e, d) = updateEstimate(p.estimate, p.deviation, a);
      p
        ..estimate = e
        ..deviation = d;
      if (p.calibration.length >= config.calibrationLength) {
        p.calibrated = true;
      }
      await store.saveProfile(p);
      return;
    }
    final c = active!;
    final first = c.currentCycle?.number == 1;
    await store.recordAttempt(c, a);
    // Only first exposures move the estimate: later cycles test memory.
    if (first) {
      final (e, d) = updateEstimate(p.estimate, p.deviation, a);
      p
        ..estimate = e
        ..deviation = d;
      await store.saveProfile(p);
    }
  }

  // --- downloads and imports -------------------------------------------------

  bool _cancelDownload = false;
  bool downloading = false;
  DownloadProgress? progress;
  String? downloadError;

  void cancelDownload() => _cancelDownload = true;

  /// Downloads [count] puzzles from the Lichess puzzle API, [batch] at a
  /// time, cycling through [themes] ('mix' for any). Valid new puzzles
  /// are added in one write at the end (or when cancelled, the ones
  /// already fetched); a failure keeps the catalogue as it was.
  Future<ImportReport?> download({
    int count = 200,
    List<String> themes = const ['mix'],
    int batch = 50,
  }) async {
    if (downloading) return null;
    downloading = true;
    _cancelDownload = false;
    downloadError = null;
    progress = DownloadProgress(0, count);
    notifyListeners();
    final fetched = <Puzzle>[];
    var rejected = 0;
    try {
      var i = 0;
      while (fetched.length < count && !_cancelDownload) {
        final angle = themes[i++ % themes.length];
        final nb = math.min(batch, count - fetched.length);
        final uri = Uri.https('lichess.org', '/api/puzzle/batch/$angle', {
          'nb': '$nb',
        });
        final body = await _fetch(uri);
        final list =
            (jsonDecode(body) as Map<String, dynamic>)['puzzles'] as List;
        if (list.isEmpty) break;
        for (final j in list) {
          try {
            fetched.add(
              Puzzle.fromLichessApi(
                j as Map<String, dynamic>,
                importedAt: DateTime.now(),
              ),
            );
          } on FormatException {
            rejected++;
          } on TypeError {
            rejected++;
          }
        }
        progress = DownloadProgress(fetched.length, count);
        notifyListeners();
      }
      final report = await catalogue.addAll(
        fetched,
        source: 'Lichess puzzle API (${themes.join(', ')})',
      );
      return ImportReport(
        added: report.added,
        duplicates: report.duplicates,
        rejected: report.rejected + rejected,
        reasons: report.reasons,
      );
    } on OnlineException catch (e) {
      downloadError = e.message;
    } on FormatException {
      downloadError = 'Lichess sent an unexpected answer';
    } finally {
      downloading = false;
      notifyListeners();
    }
    return null;
  }

  Future<String> _fetch(Uri uri) async {
    final HttpReply r;
    try {
      r = await _get(uri, 'application/json');
    } on TimeoutException {
      throw const OnlineException('Lichess took too long to answer');
    } on SocketException {
      throw const OnlineException('No internet connection');
    } on HandshakeException {
      throw const OnlineException('Secure connection failed');
    } on HttpException {
      throw const OnlineException('The connection was interrupted');
    }
    return switch (r.status) {
      200 => r.body,
      429 => throw const OnlineException(
        'Lichess is rate-limiting requests; wait a minute and try again',
      ),
      >= 500 => throw const OnlineException(
        'Lichess is having problems right now',
      ),
      _ => throw OnlineException('Lichess returned an error (${r.status})'),
    };
  }

  /// Imports a Lichess puzzle CSV (decompressed) from [path], reading it
  /// line by line and keeping a random sample of at most [max] valid
  /// puzzles, so even the full database fits in memory.
  Future<ImportReport> importCsv(String path, {int max = 20000}) async {
    final rng = math.Random();
    final sample = <Puzzle>[];
    var seen = 0, rejected = 0;
    final lines = File(path)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty || line.startsWith('PuzzleId')) continue;
      final Puzzle p;
      try {
        p = Puzzle.fromLichessCsv(line, importedAt: DateTime.now());
      } on FormatException {
        rejected++;
        continue;
      }
      if (validatePuzzle(p) != null) {
        rejected++;
        continue;
      }
      seen++;
      if (sample.length < max) {
        sample.add(p);
      } else {
        final j = rng.nextInt(seen);
        if (j < max) sample[j] = p;
      }
    }
    final r = await catalogue.addAll(
      sample,
      source: 'CSV file ${path.split(RegExp(r'[\\/]')).last}',
    );
    return ImportReport(
      added: r.added,
      duplicates: r.duplicates,
      rejected: r.rejected + rejected,
      reasons: r.reasons,
    );
  }

  @override
  void dispose() {
    _reply?.cancel();
    store.removeListener(notifyListeners);
    catalogue.removeListener(notifyListeners);
    super.dispose();
  }
}
