import 'board/board_shape.dart';

import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/eval.dart';
import '../audio/sound_service.dart';
import '../audio/sounds.dart';
import '../analysis/openings.dart';
import '../analysis/review.dart';
import '../analysis/review_runner.dart';
import '../chess/chess_game.dart';
import '../engine/engine_service.dart';
import '../engine/uci.dart';
import '../online/online_games.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import '../training/blunder_store.dart';

/// State of the Analyze screen: the game, the shown ply, live engine output
/// and the game review.
class AnalysisController extends ChangeNotifier {
  AnalysisController({
    required this.engine,
    required this.store,
    required this.settings,
    this.sound,
    this.blunders,
  }) {
    settings.addListener(_onSettings);
  }

  /// Silent when null (tests).
  final SoundService? sound;

  /// Where reviewed games leave the player's mistakes, as puzzles.
  final BlunderStore? blunders;

  final EngineService engine;
  final GameStore store;
  final Settings settings;

  ChessGame game = ChessGame.standard();
  int ply = 0;
  Side orientation = Side.white;

  /// Id of the saved game this board belongs to, if any.
  String? savedId;
  bool dirty = false;

  GameReview? review;
  List<MoveReview?> moveReviews = const [];

  /// Moves tried on the board on top of a loaded game: the game's first
  /// [branch] moves followed by the user's own. The game itself and its
  /// review are never changed by them. Null while on the game.
  ChessGame? variation;
  int branch = 0;

  /// The board edits the game itself (new board, FEN set-up) instead of
  /// trying moves on the side. Off for loaded games and once analysed.
  bool freePlay = true;

  /// A background check of the shown move is pending or running.
  bool checking = false;
  String? checkError;

  /// Engine results for positions outside the stored review (what-if moves,
  /// unreviewed free-play moves), keyed by depth and FEN, so a result can
  /// only ever be shown for the position it was computed for.
  final _cache = <String, PositionAnalysis>{};

  bool engineOn = false;
  SearchResult? live;
  String? _liveFen;
  String? engineError;
  int _liveToken = 0;
  Timer? _throttle;
  Timer? _debounce;

  bool reviewing = false;
  int reviewingDepth = 0;
  bool _cancelReview = false;

  /// Starts the review asked for while the last one was still stopping.
  void Function()? _nextReview;

  /// While a review runs the board follows the position being analysed,
  /// until the user moves or navigates themselves.
  bool _followReview = false;

  /// Retry mode: the user's own mistakes, one at a time, as puzzles.
  RetryState? retry;
  bool _engineWasOn = false;

  /// Profile key of the site account the game was loaded for, if any.
  String? gameProfile;

  /// Opening book, loaded in the background at startup.
  OpeningBook? get book => bookLoaded.value;

  /// Notifies once the opening book is available.
  final bookLoaded = ValueNotifier<OpeningBook?>(null);

  bool get autoplaying => _autoplay != null;
  Timer? _autoplay;

  /// Engine line being previewed on the board: positions after each PV move.
  List<Position>? preview;
  List<String>? previewSans;
  List<String>? previewUcis;
  int previewIndex = 0;

  Thresholds get _t => settings.thresholds;

  /// The moves shown on the board: the what-if line, else the game.
  ChessGame get line => variation ?? game;

  /// The move leading to position [p] of [line] was tried by the user and is
  /// not part of the game.
  bool isWhatIf(int p) => variation != null && p > branch;
  bool get onWhatIf => isWhatIf(ply);

  Position get position => line.positionAt(ply);
  Position get shownPosition => preview?[previewIndex] ?? position;
  SavedGame? get saved => savedId == null ? null : store.byId(savedId!);

  /// Live result for the shown position only (never a stale one).
  SearchResult? get liveHere => _liveFen == position.fen ? live : null;

  /// Depth used to check moves: the review's, so evaluations stay comparable.
  int get checkDepth => review?.depth ?? settings.reviewDepth;

  /// Analysis of position [p] of [line]: the game review where the line
  /// still follows the game, else a background check result.
  PositionAnalysis? analysisAt(int p) {
    final r = review;
    if (!isWhatIf(p) && r != null && p < r.positions.length) {
      final a = r.positions[p];
      if (a != null) return a;
    }
    return _cache[_key(line.positionAt(p), checkDepth)];
  }

  static String _key(Position pos, int depth) => '$depth ${pos.fen}';

  /// Classification of the move leading to position [p] of [line], or null
  /// while either side of it has not been analysed.
  MoveReview? reviewAt(int p) {
    if (p <= 0 || p > line.length) return null;
    if (!isWhatIf(p) && p - 1 < moveReviews.length) {
      final m = moveReviews[p - 1];
      if (m != null) return m;
    }
    final a = analysisAt(p - 1), b = analysisAt(p);
    if (a == null || b == null) return null;
    final opts = settings.classOptions;
    final b0 = book;
    final inBook =
        b0 != null &&
        opts.theory &&
        line.startsFromStandard &&
        line.plies.take(p).every((x) => b0.contains(x.after));
    return reviewMove(line, p - 1, a, b, _t, options: opts, inBook: inBook);
  }

  /// Best evaluation available for the shown position: live engine, then the
  /// stored review, then the rules (mate/stalemate).
  Eval? get currentEval {
    if (preview != null) return null;
    final l = liveHere?.best?.eval;
    if (l != null) return l;
    final r = reviewHere;
    if (r != null) return r.eval;
    return terminalEval(position);
  }

  PositionAnalysis? get reviewHere => analysisAt(ply);

  /// Review of the move that led to the current position.
  MoveReview? get lastMoveReview => reviewAt(ply);

  /// Opening name from the book, else the PGN header.
  String? get openingName {
    final o = book?.openingOf(game);
    if (o != null) return '${o.$1} ${o.$2}';
    final h = game.headers['Opening'];
    return h == null || h == '?' ? null : h;
  }

  void setBook(OpeningBook b) {
    bookLoaded.value = b;
    _refreshReview();
    notifyListeners();
  }

  List<MoveReview?> _review(GameReview r) =>
      reviewMoves(game, r, _t, options: settings.classOptions, book: book);

  // --- navigation & editing ------------------------------------------------

  /// Steps through the game one move per second.
  void toggleAutoplay() {
    if (_autoplay != null) {
      _stopAutoplay();
      notifyListeners();
      return;
    }
    _followReview = false;
    if (ply >= line.length) goTo(0);
    _autoplay = Timer.periodic(const Duration(seconds: 1), (_) {
      if (ply >= line.length) {
        _stopAutoplay();
        notifyListeners();
      } else {
        _go(ply + 1);
      }
    });
    notifyListeners();
  }

  void _stopAutoplay() {
    _autoplay?.cancel();
    _autoplay = null;
  }

  void goTo(int p) {
    _stopAutoplay();
    _followReview = false;
    _go(p);
  }

  void _go(int p, {bool quiet = false}) {
    p = p.clamp(0, line.length);
    if (p == ply && preview == null) return;
    final moved = p != ply;
    final back = p < ply;
    ply = p;
    if (moved && !quiet) _stepSound(back: back);
    checkError = null;
    _clearPreview();
    notifyListeners();
    _scheduleLive();
  }

  /// The sound of the move that led to the shown position, so stepping
  /// through a game with the arrow keys sounds like playing it.
  /// Stepping back is only a piece returning, so it never re-announces a
  /// capture or a check.
  void _stepSound({bool back = false}) {
    if (back) {
      unawaited(sound?.play(Sfx.move));
      return;
    }
    if (ply == 0) return;
    final m = Move.parse(line.plies[ply - 1].uci);
    if (m == null) return;
    unawaited(sound?.play(moveSound(line.positionAt(ply - 1), m)));
  }

  /// Jumps to position [p] of the game itself, leaving any what-if line.
  /// [quiet] leaves out the move's sound (dragging along the graph).
  void goToGame(int p, {bool quiet = false}) {
    _stopAutoplay();
    _followReview = false;
    if (variation == null) return _go(p, quiet: quiet);
    variation = null;
    ply = p.clamp(0, game.length);
    if (!quiet) _stepSound();
    checkError = null;
    _clearPreview();
    notifyListeners();
    _scheduleLive();
  }

  /// Leaves the what-if line at the move where it left the game.
  void backToGame() => goToGame(branch);

  /// Takes back the last what-if move.
  void undoWhatIf() {
    final v = variation;
    if (v == null) return;
    if (v.length - 1 <= branch) return backToGame();
    _setLine(
      ChessGame(
        initial: v.initial,
        plies: v.plies.sublist(0, v.length - 1),
        headers: v.headers,
      ),
      v.length - 1,
    );
  }

  void flip() {
    orientation = orientation.opposite;
    notifyListeners();
  }

  /// Plays a move from the board. On a loaded game the move starts (or
  /// continues) a what-if line and the game is left untouched. In free play
  /// it edits the game; then it returns the previous game if later moves
  /// were discarded, so the UI can offer an undo.
  ChessGame? userMove(Move move) {
    final next = line.play(ply, move);
    if (next == null) return null;
    _followReview = false;
    var sfx = moveSound(position, move);
    Sfx? lead;
    final r = retry;
    if (r != null && r.awaitingMove) {
      if (position.makeSan(move).$2 != r.current.bestSan) {
        r.phase = RetryPhase.wrong;
        r.wrongSan = position.makeSan(move).$2;
        unawaited(sound?.play(Sfx.wrong));
        notifyListeners();
        return null; // the board keeps the position; try again
      }
      r.phase = RetryPhase.solved;
      r.found++;
      sfx = Sfx.correct;
      lead = pieceSound(position, move);
    }
    unawaited(sound?.play(sfx, after: lead));
    if (!freePlay) {
      _setLine(next, ply + 1);
      return null;
    }
    final truncated = next != game && ply < game.length ? game : null;
    _setGame(next, ply + 1);
    return truncated;
  }

  /// Shows [next] at [atPly] as a what-if line, or as the game again when it
  /// only repeats the game's own moves.
  void _setLine(ChessGame next, int atPly) {
    var common = 0;
    while (common < next.length &&
        common < game.length &&
        next.plies[common].uci == game.plies[common].uci) {
      common++;
    }
    variation = common == next.length ? null : next;
    branch = common;
    ply = atPly.clamp(0, line.length);
    checkError = null;
    _clearPreview();
    notifyListeners();
    _scheduleLive();
  }

  void _setGame(ChessGame next, int atPly) {
    if (!identical(next, game)) dirty = true;
    game = next;
    ply = atPly.clamp(0, game.length);
    _refreshReview();
    _clearPreview();
    notifyListeners();
    _scheduleLive();
  }

  void load(
    ChessGame g, {
    SavedGame? from,
    int atPly = 0,
    Side? orientation,
    String? profile,
  }) {
    cancelReview();
    _stopAutoplay();
    game = g;
    variation = null;
    freePlay = g.length == 0;
    checkError = null;
    // shortcut: the cache is only cleared when it grows large; fine for a
    // desktop session, revisit if positions ever carry more data.
    if (_cache.length > 5000) _cache.clear();
    ply = atPly.clamp(0, g.length);
    savedId = from?.id;
    gameProfile = profile ?? from?.profile;
    dirty = false;
    review = from?.review;
    this.orientation = orientation ?? from?.myColor ?? Side.white;
    _refreshReview();
    _clearPreview();
    live = null;
    notifyListeners();
    _scheduleLive();
  }

  void loadSaved(SavedGame s, {int atPly = 0}) =>
      load(s.game, from: s, atPly: atPly);

  /// Opens a game fetched for [profile]. A copy kept in local history (same
  /// game URL) is reopened with its saved analysis.
  void openOnline(OnlineGame g, {required String profile}) {
    final stored = _findStored(g.game);
    if (stored != null) return loadSaved(stored);
    load(
      g.game,
      profile: profile,
      orientation: GameStore.detectColor(g.game, settings.myNames),
    );
  }

  /// The saved copy of [g], matched by its game URL.
  SavedGame? _findStored(ChessGame g) {
    final link = _link(g);
    if (link == null) return null;
    for (final s in store.games) {
      if (_link(s.game) == link) return s;
    }
    return null;
  }

  static String? _link(ChessGame g) {
    final l = g.headers['Link'] ?? g.headers['Site'];
    return l != null && l.startsWith('http') ? l : null;
  }

  void newGame() => load(ChessGame.standard());

  void _refreshReview() {
    if (review != null && !review!.matches(game)) {
      // Moves changed: keep the analysed positions that still apply.
      review = _realign(review!, game);
    }
    moveReviews = review == null ? const [] : _review(review!);
  }

  static GameReview? _realign(GameReview r, ChessGame g) {
    var common = 0;
    while (common < r.moves.length &&
        common < g.length &&
        r.moves[common] == g.plies[common].uci) {
      common++;
    }
    if (common == 0 && r.positions.first == null) return null;
    return GameReview(
      depth: r.depth,
      engine: r.engine,
      moves: [for (final p in g.plies) p.uci],
      positions: [
        for (var i = 0; i <= g.length; i++) i <= common ? r.positions[i] : null,
      ],
      createdAt: r.createdAt,
    );
  }

  void _onSettings() {
    _refreshReview();
    notifyListeners();
  }

  // --- saving ----------------------------------------------------------------

  /// Writes the game (and its analysis) to local history.
  Future<SavedGame> save({bool asNew = false}) async {
    final existing = asNew ? null : saved ?? _findStored(game);
    final s = existing == null
        ? SavedGame(
            id: newId(),
            pgn: game.toPgn(),
            addedAt: DateTime.now(),
            myColor: GameStore.detectColor(game, settings.myNames),
            review: review,
            profile: gameProfile,
          )
        : existing.copyWith(
            pgn: game.toPgn(),
            review: review,
            clearReview: review == null,
          );
    await store.upsert(s);
    savedId = s.id;
    dirty = false;
    notifyListeners();
    return s;
  }

  String exportPgn() {
    final comments = <int, String>{};
    final nags = <int, int>{};
    for (final m in moveReviews) {
      if (m == null) continue;
      final nag = switch (m.cls) {
        MoveClass.inaccuracy => 6,
        MoveClass.mistake => 2,
        MoveClass.blunder => 4,
        _ => null,
      };
      if (nag != null) {
        nags[m.ply] = nag;
        comments[m.ply] =
            '${m.cls.label}. ${m.explanation} [Stockfish depth ${m.depth}]';
      }
    }
    return game.toPgn(comments: comments, nags: nags);
  }

  // --- live engine -----------------------------------------------------------

  void toggleEngine() {
    engineOn = !engineOn;
    if (!engineOn) {
      _liveToken++;
      engine.stop();
    }
    notifyListeners();
    _scheduleLive();
  }

  bool _livePaused = false;

  /// Rate every move that is shown, not only the ones tried on the board.
  /// For a position with no game review, such as a puzzle.
  bool rateEveryMove = false;

  /// Arrows and circles drawn on the board. They go when the position changes.
  final shapes = <BoardShape>[];

  void toggleShape(BoardShape s) {
    shapes.toggle(s);
    notifyListeners();
  }

  void clearShapes() {
    if (shapes.isEmpty) return;
    shapes.clear();
    notifyListeners();
  }

  /// Stops live analysis while the window is not in front (another game,
  /// minimised) and starts it again in [resumeLive].
  void pauseLive() {
    if (!engineOn) return;
    _livePaused = true;
    toggleEngine();
  }

  void resumeLive() {
    if (!_livePaused) return;
    _livePaused = false;
    if (!engineOn) toggleEngine();
  }

  /// The shown move should be checked in the background: it was tried on
  /// the board (what-if or free play) and is not rated yet.
  bool get _needsCheck =>
      ply > 0 &&
      (onWhatIf || freePlay || rateEveryMove) &&
      checkError == null &&
      !settings.hideClassifications &&
      reviewAt(ply) == null;

  /// Re-runs a background move check that failed.
  void retryCheck() {
    checkError = null;
    notifyListeners();
    _scheduleLive();
  }

  /// Queues engine work for the shown position: first the move check, then
  /// live analysis if it is on. Every change of position bumps the token, so
  /// older work stops and its results are never shown for the new position.
  void _scheduleLive() {
    _debounce?.cancel();
    _liveToken++;
    checking = !reviewing && _needsCheck;
    if (reviewing || (!engineOn && !checking)) return;
    engine.stop();
    _debounce = Timer(const Duration(milliseconds: 120), _runEngine);
  }

  Future<void> _runEngine() async {
    final token = ++_liveToken;
    if (checking && !await _runCheck(token)) return;
    if (engineOn && token == _liveToken) await _runLive(token);
  }

  /// Analyses the positions before and after the shown move at [checkDepth]
  /// (the same search a review does). Returns false if it did not finish.
  Future<bool> _runCheck(int token) async {
    final l = line, p = ply, depth = checkDepth;
    try {
      final e = await engine.engine;
      for (final i in [p - 1, p]) {
        if (token != _liveToken) return false;
        if (analysisAt(i) != null) continue;
        final r = await analysePosition(e, l, i, depth);
        if (r == null) return false; // stopped by newer work
        _cache[_key(l.positionAt(i), depth)] = r;
      }
      return token == _liveToken;
    } on EngineException catch (e) {
      if (token == _liveToken) checkError = e.message;
      return false;
    } catch (e) {
      if (token == _liveToken) checkError = engine.error ?? '$e';
      return false;
    } finally {
      if (token == _liveToken) {
        checking = false;
        notifyListeners();
      }
    }
  }

  Future<void> _runLive(int token) async {
    final pos = position;
    final l = line, atPly = ply, fen = pos.fen;
    if (pos.isGameOver) {
      live = null;
      _liveFen = null;
      notifyListeners();
      return;
    }
    try {
      final e = await engine.engine;
      if (token != _liveToken) return;
      engineError = null;
      final r = await e.search(
        fen: l.initialFen,
        moves: l.ucisBefore(atPly),
        turn: pos.turn,
        depth: settings.timeLimitOn ? null : settings.liveDepth,
        movetime: settings.timeLimitOn
            ? Duration(seconds: settings.timeLimitSec)
            : null,
        multiPv: settings.multiPv,
        onUpdate: (p) {
          if (token != _liveToken) return;
          live = p;
          _liveFen = fen;
          _throttle ??= Timer(const Duration(milliseconds: 150), () {
            _throttle = null;
            notifyListeners();
          });
        },
      );
      if (token != _liveToken) return;
      if (r.best != null) {
        live = r;
        _liveFen = fen;
      }
      notifyListeners();
    } on EngineException catch (e) {
      engineError = e.message;
      engineOn = false;
      notifyListeners();
    } catch (e) {
      engineError = engine.error ?? '$e';
      engineOn = false;
      notifyListeners();
    }
  }

  // --- review ----------------------------------------------------------------

  /// Analyses the whole game at the review depth (or [depth] for a deeper
  /// review). Results stay in memory; with local history on, the game and
  /// its analysis are also saved.
  Future<void> startReview({int? depth}) async {
    if (game.length == 0) return;
    if (reviewing) {
      // The last game's review is still stopping: start after it.
      if (_cancelReview) _nextReview = () => startReview(depth: depth);
      return;
    }
    reviewing = true;
    // From now on board moves are what-ifs; the reviewed game stays as is.
    freePlay = false;
    checking = false;
    reviewingDepth = depth ?? settings.reviewDepth;
    _cancelReview = false;
    _followReview = true;
    _stopAutoplay();
    _liveToken++;
    engine.stop();
    engineError = null;
    notifyListeners();
    try {
      if (settings.saveHistory) await save();
      final e = await engine.engine;
      final reviewedGame = game;
      final result = await runReview(
        engine: e,
        game: reviewedGame,
        depth: reviewingDepth,
        resume: review,
        isCancelled: () => _cancelReview || !identical(game, reviewedGame),
        onProgress: (partial) {
          if (!identical(game, reviewedGame)) return;
          review = partial;
          moveReviews = _review(partial);
          if (_followReview) {
            final at = partial.positions.lastIndexWhere((p) => p != null);
            if (at >= 0 && at != ply) {
              variation = null;
              ply = at;
              _stepSound();
              _clearPreview();
            }
          }
          notifyListeners();
        },
      );
      if (identical(game, reviewedGame)) {
        review = result;
        _refreshReview();
        if (result.complete && me != null) {
          await blunders?.addFrom(
            game,
            retryCandidates,
            result,
            playedAt: saved?.date,
          );
        }
        final s = saved;
        if (s != null && settings.saveHistory) {
          await store.upsert(s.copyWith(review: result));
        }
      }
    } on EngineException catch (e) {
      engineError = e.message;
    } catch (e) {
      engineError = engine.error ?? '$e';
    } finally {
      reviewing = false;
      _followReview = false;
      notifyListeners();
      _scheduleLive();
      final next = _nextReview;
      _nextReview = null;
      next?.call();
    }
  }

  void cancelReview() {
    if (!reviewing) return;
    _nextReview = null;
    _cancelReview = true;
    engine.stop();
  }

  double get reviewProgress =>
      review == null ? 0 : review!.analysedCount / review!.positions.length;

  // --- threats ----------------------------------------------------------------

  Threat? _threat;
  bool findingThreat = false;

  /// What the opponent would play in the shown position if it were their
  /// turn, once asked for.
  Threat? get threat => _threat?.fen == position.fen ? _threat : null;

  /// Passing is impossible while in check, so there is no threat to show.
  bool get canShowThreat =>
      !reviewing &&
      !findingThreat &&
      retry == null &&
      preview == null &&
      !position.isCheck &&
      !position.isGameOver;

  Future<void> toggleThreat() async {
    if (threat != null) {
      _threat = null;
      notifyListeners();
      return;
    }
    if (!canShowThreat) return;
    final fen = position.fen;
    // The same position with the other side to move.
    final parts = fen.split(' ');
    parts[1] = parts[1] == 'w' ? 'b' : 'w';
    parts[3] = '-';
    final Position passed;
    try {
      passed = Chess.fromSetup(Setup.parseFen(parts.join(' ')));
    } on PositionSetupException {
      return;
    }
    _debounce?.cancel();
    final token = ++_liveToken;
    engine.stop();
    findingThreat = true;
    notifyListeners();
    try {
      final e = await engine.engine;
      final r = await e.search(
        fen: passed.fen,
        turn: passed.turn,
        depth: checkDepth,
      );
      final m = r.bestMove == null ? null : Move.parse(r.bestMove!);
      if (token == _liveToken && m is NormalMove && passed.isLegal(m)) {
        _threat = Threat(fen, m, passed.makeSan(m).$2);
      }
    } on EngineException catch (e) {
      engineError = e.message;
    } finally {
      findingThreat = false;
      notifyListeners();
      // Live analysis was interrupted for this; pick it up again.
      if (token == _liveToken) _scheduleLive();
    }
  }

  // --- learn from your mistakes ----------------------------------------------

  /// The side the player had in this game, when it can be told.
  Side? get me =>
      saved?.myColor ?? GameStore.detectColor(game, settings.myNames);

  /// The player's own mistakes and blunders that have a known better move.
  List<MoveReview> get retryCandidates =>
      review == null ? const [] : mistakesOf(moveReviews, me);

  bool get canRetry => !reviewing && retryCandidates.isNotEmpty;

  /// True while the answer must stay hidden (arrows, engine line).
  bool get hidesAnswer => retry?.awaitingMove ?? false;

  /// Starts at [at] (a mistake from the list) or the first one.
  void startRetry({MoveReview? at}) {
    final c = retryCandidates;
    if (c.isEmpty || reviewing) return;
    _stopAutoplay();
    _followReview = false;
    _engineWasOn = engineOn;
    if (engineOn) toggleEngine();
    live = null;
    _liveFen = null;
    retry = RetryState(c);
    _retryShow(at == null ? 0 : max(0, c.indexWhere((m) => m.ply == at.ply)));
  }

  void _retryShow(int i) {
    final r = retry!;
    r.index = i;
    r.phase = RetryPhase.asking;
    r.wrongSan = null;
    r.hinted = false;
    if (!r.finished) {
      orientation = r.current.mover;
      goToGame(r.current.ply);
    }
    notifyListeners();
  }

  void retryNext() => _retryShow(retry!.index + 1);

  void retryHint() {
    retry!.hinted = true;
    notifyListeners();
  }

  /// Plays the best move on the board.
  void retryShowSolution() {
    final r = retry!;
    final uci = review!.positions[r.current.ply]!.bestMove!;
    final g = line.playUci(ply, uci);
    final m = Move.parse(uci);
    if (g == null || m == null) return;
    r.phase = RetryPhase.shown;
    unawaited(sound?.play(moveSound(position, m)));
    _setLine(g, ply + 1);
  }

  void exitRetry() {
    if (retry == null) return;
    retry = null;
    if (_engineWasOn && !engineOn) toggleEngine();
    notifyListeners();
  }

  // --- engine line preview -------------------------------------------------

  void previewLine(List<String> ucis, int index) {
    final positions = <Position>[];
    final sans = <String>[];
    var p = position;
    for (final u in ucis) {
      final m = Move.parse(u);
      if (m == null || !p.isLegal(m)) break;
      final (next, san) = p.makeSan(m);
      positions.add(next);
      sans.add(san);
      p = next;
    }
    if (positions.isEmpty) return;
    preview = positions;
    previewSans = sans;
    previewUcis = ucis.take(positions.length).toList();
    previewIndex = index.clamp(0, positions.length - 1);
    notifyListeners();
  }

  void previewStep(int delta) {
    if (preview == null) return;
    final from = previewIndex;
    previewIndex = (previewIndex + delta).clamp(0, preview!.length - 1);
    if (previewIndex < from) unawaited(sound?.play(Sfx.move));
    if (previewIndex > from) {
      // previewIndex is at least 1 here, having just moved forward.
      final m = Move.parse(previewUcis![previewIndex])!;
      unawaited(sound?.play(moveSound(preview![previewIndex - 1], m)));
    }
    notifyListeners();
  }

  void closePreview() {
    _clearPreview();
    notifyListeners();
  }

  /// Adds the previewed engine moves (up to the shown one) to the game.
  void playPreview() {
    final ucis = previewUcis;
    if (ucis == null) return;
    var g = line;
    var p = ply;
    for (final u in ucis.take(previewIndex + 1)) {
      final next = g.playUci(p, u);
      if (next == null) break;
      g = next;
      p++;
    }
    freePlay ? _setGame(g, p) : _setLine(g, p);
  }

  void _clearPreview() {
    shapes.clear();
    preview = null;
    previewSans = null;
    previewUcis = null;
    previewIndex = 0;
  }

  @override
  void dispose() {
    settings.removeListener(_onSettings);
    _stopAutoplay();
    _throttle?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}

enum RetryPhase { asking, wrong, solved, shown }

/// Progress through the player's mistakes in retry mode.
class RetryState {
  RetryState(this.moves);

  final List<MoveReview> moves;
  int index = 0;
  RetryPhase phase = RetryPhase.asking;

  /// The wrong move just tried, in SAN.
  String? wrongSan;
  bool hinted = false;

  /// Positions solved so far.
  int found = 0;

  bool get finished => index >= moves.length;
  MoveReview get current => moves[index];

  /// The board waits for the player's answer.
  bool get awaitingMove =>
      !finished && (phase == RetryPhase.asking || phase == RetryPhase.wrong);
}

/// The opponent's intended [move] in the position [fen].
class Threat {
  const Threat(this.fen, this.move, this.san);
  final String fen;
  final NormalMove move;
  final String san;
}
