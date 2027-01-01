import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/widgets.dart';

import '../analysis/bulk_review.dart';
import '../analysis/insights_controller.dart';
import '../analysis/review.dart' show mistakesOf;
import '../audio/sound_service.dart';
import '../chess/chess_game.dart';
import '../engine/engine_service.dart';
import '../library/learning_store.dart';
import '../online/game_watcher.dart';
import '../online/games_browser.dart';
import '../online/profiles.dart';
import '../storage/custom_looks.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import '../training/blunder_store.dart';
import '../training/coordinates.dart';
import '../training/endgame_progress.dart';
import '../training/focus_store.dart';
import '../training/refutation.dart';
import '../training/remediation.dart' show OpeningFocus;
import '../training/repertoire_store.dart';
import '../training/training_controller.dart';
import 'analysis_controller.dart';

/// Tab numbers, which are also the order of the pages in the app's shell.
const analyzeTab = 0,
    trainingTab = 1,
    gamesTab = 2,
    insightsTab = 3,
    settingsTab = 4,
    libraryTab = 5,
    boardTab = 6,
    todayTab = 7;

/// One short engine search for the line that punishes a wrong move, shared by
/// every trainer. It never starts while a bulk review or an analysis review
/// owns the engine (a new search would stop theirs), and it pauses live
/// analysis for its duration.
PvFetcher refutationSearch({
  required EngineService engine,
  required AnalysisController analysis,
  BulkReviewer? bulk,
}) {
  final search = engineFetcher(
    () => engine.engine,
    busy: () => (bulk?.running ?? false) || analysis.reviewing,
  );
  return (fen) async {
    final wasOn = analysis.engineOn;
    analysis.pauseLive();
    try {
      return await search(fen);
    } finally {
      if (wasOn) analysis.resumeLive();
    }
  };
}

/// Turns the player's mistakes in a reviewed game into Your blunders puzzles.
/// It shares the analysis Insights makes of the same game, so none is repeated.
Future<void> Function(SavedGame, {bool write}) blunderCollector({
  required BlunderStore blunders,
  required Settings settings,
  required AnalysisController analysis,
}) => (g, {write = true}) async {
  final me = g.myColor, review = g.review;
  if (me == null || review == null) return;
  final a = sharedInsightsCache.get(
    g,
    settings.thresholds,
    settings.classOptions,
    analysis.book,
  );
  await blunders.addFrom(
    g.game,
    mistakesOf(a.reviews, me),
    review,
    playedAt: g.date,
    gameId: g.id,
    write: write,
  );
};

/// Adds the mistakes of every game reviewed so far to Your blunders, once per
/// installation. The newest games go first, and the UI gets a turn after each
/// game. Interrupted, it starts over next time; known positions are skipped.
Future<void> backfillBlunders({
  required GameStore store,
  required BlunderStore blunders,
  required Settings settings,
  required AnalysisController analysis,
}) async {
  if (settings.blundersBackfilled) return;
  final games = [
    for (final g in store.games)
      if (g.myColor != null &&
          g.review != null &&
          g.review!.complete &&
          g.review!.matches(g.game))
        g,
  ]..sort((a, b) => b.date.compareTo(a.date));
  if (games.isEmpty) return;
  final collect = blunderCollector(
    blunders: blunders,
    settings: settings,
    analysis: analysis,
  );
  for (final g in games) {
    await collect(g, write: false);
    await Future<void>.delayed(Duration.zero);
  }
  await blunders.save();
  await settings.update((s) => s.blundersBackfilled = true);
}

/// App-wide objects, available to every screen via [Services.of].
class Services extends InheritedWidget {
  Services({
    super.key,
    required this.store,
    required this.settings,
    required this.engine,
    required this.analysis,
    required this.browser,
    required this.training,
    required this.tab,
    this.sound,
    this.profiles,
    this.bulk,
    this.watcher,
    EndgameProgress? endgames,
    LearningStore? learning,
    RepertoireStore? repertoires,
    this.focus,
    this.looks,
    required super.child,
  }) : endgames = endgames ?? EndgameProgress(),
       learning = learning ?? LearningStore(),
       repertoires = repertoires ?? RepertoireStore();

  /// Cached public player profiles (null in most tests).
  final ProfileStore? profiles;

  /// Reviews downloaded games in the background (null in most tests).
  final BulkReviewer? bulk;

  /// Imports and reviews games as they are finished (null in most tests).
  final GameWatcher? watcher;

  /// The app's sound player (null in tests).
  final SoundService? sound;

  final GameStore store;
  final Settings settings;
  final EngineService engine;
  final AnalysisController analysis;

  /// Recent games of the selected Lichess / Chess.com profile.
  final GamesBrowser browser;

  /// Which endgame drills are solved.
  final EndgameProgress endgames;

  /// Imported studies and what the player knows of them.
  final RepertoireStore repertoires;

  /// Which lesson practice positions are solved.
  final LearningStore learning;

  /// The habit being worked on (null in most tests).
  final FocusStore? focus;

  /// The player's own board themes and piece sets.
  final CustomLooks? looks;

  /// Puzzle Training (Woodpecker method).
  final TrainingController training;

  /// The section on screen: [todayTab], [gamesTab] and so on.
  final ValueNotifier<int> tab;

  /// The report on the player's reviewed games, shared by Today and Insights
  /// and kept up to date from its first use.
  late final InsightsController insights = _watchInsights();

  InsightsController _watchInsights() {
    final c = InsightsController(cache: sharedInsightsCache);
    void refresh() => c.refresh(
      store.games,
      settings.thresholds,
      options: settings.classOptions,
      book: analysis.book,
    );
    store.addListener(refresh);
    settings.addListener(refresh);
    analysis.bookLoaded.addListener(refresh);
    refresh();
    return c;
  }

  /// The page of the Board section; null is the study board.
  final ValueNotifier<Drill?> drill = ValueNotifier(null);

  /// The section a game or position was opened from, to go back to; null when
  /// the player went to Analyze directly.
  final ValueNotifier<int?> analysisFrom = ValueNotifier(null);

  /// The page of the Library: the name of one shelf, or null for every
  /// lesson.
  final ValueNotifier<String?> libraryPage = ValueNotifier(null);

  /// The analysis board of a finished puzzle. It has its own game and
  /// engine state, so it never touches what Analyze is showing.
  final ValueNotifier<AnalysisController?> puzzleBoard = ValueNotifier(null);

  /// Opens [g] on a board of its own, at the first move the solver faces.
  void analysePuzzle(ChessGame g, {required Side orientation}) {
    closePuzzleAnalysis();
    analysis.pauseLive();
    puzzleBoard.value =
        AnalysisController(
            engine: engine,
            store: store,
            settings: settings,
            sound: sound,
          )
          ..rateEveryMove = true
          ..load(g, atPly: 1, orientation: orientation)
          ..toggleEngine();
  }

  void closePuzzleAnalysis() {
    final board = puzzleBoard.value;
    if (board == null) return;
    puzzleBoard.value = null;
    if (board.engineOn) board.toggleEngine();
    // After this frame, when nothing listens to it any more.
    WidgetsBinding.instance.addPostFrameCallback((_) => board.dispose());
    analysis.resumeLive();
  }

  /// These objects with another analysis board, for a screen of its own.
  Services withAnalysis(AnalysisController board, Widget child) => Services(
    store: store,
    settings: settings,
    engine: engine,
    analysis: board,
    browser: browser,
    training: training,
    // Of its own, so loading a game there leaves the app's section alone.
    tab: ValueNotifier(analyzeTab),
    sound: sound,
    profiles: profiles,
    bulk: bulk,
    watcher: watcher,
    endgames: endgames,
    learning: learning,
    repertoires: repertoires,
    focus: focus,
    looks: looks,
    child: child,
  );

  /// Goes to Analyze, remembering the section to go back to.
  void showAnalysis() {
    closePuzzleAnalysis();
    if (tab.value == analyzeTab) return;
    analysisFrom.value = tab.value;
    tab.value = analyzeTab;
  }

  /// Goes to a section.
  void go(int section) {
    analysisFrom.value = null;
    closePuzzleAnalysis();
    tab.value = section;
  }

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>()!;

  /// The refutation search over this app's engine (see [refutationSearch]).
  PvFetcher get refuter =>
      refutationSearch(engine: engine, analysis: analysis, bulk: bulk);

  /// Shows one page of the Training section.
  void openTraining([
    TrainingPage page = TrainingPage.puzzles,
    OpeningFocus? opening,
    String? endgameDrill,
  ]) {
    training
      ..openingFocus = opening
      ..endgameDrill = endgameDrill;
    if (opening != null || endgameDrill != null) training.linkSerial++;
    training.page.value = page;
    go(trainingTab);
  }

  /// Shows one page of the Board section.
  void openBoard([Drill? page]) {
    drill.value = page;
    go(boardTab);
  }

  /// Shows one page of the Library: a shelf, or every lesson when null.
  void openLibrary([String? shelf]) {
    libraryPage.value = shelf;
    go(libraryTab);
  }

  /// Opens a saved game on the analysis board.
  void open(SavedGame g, {int atPly = 0}) {
    analysis.loadSaved(g, atPly: atPly);
    showAnalysis();
  }

  /// Opens a saved game, and analyses it if that has not been done yet.
  void review(SavedGame g) {
    // Already being analysed: opening it again would start that over.
    if (analysis.reviewing && analysis.savedId == g.id) return showAnalysis();
    open(g);
    // A bulk review is using the engine: leave it be.
    if (!g.reviewed && !(bulk?.running ?? false)) analysis.startReview();
  }

  @override
  bool updateShouldNotify(Services old) => false;
}
