import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/widgets.dart';

import '../analysis/bulk_review.dart';
import '../audio/sound_service.dart';
import '../chess/chess_game.dart';
import '../engine/engine_service.dart';
import '../library/learning_store.dart';
import '../online/games_browser.dart';
import '../online/profiles.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import '../training/coordinates.dart';
import '../training/endgame_progress.dart';
import '../training/focus_store.dart';
import '../training/refutation.dart';
import '../training/remediation.dart' show OpeningFocus;
import '../training/training_controller.dart';
import 'analysis_controller.dart';

const trainingTab = 1;
const boardTab = 6;
const libraryTab = 5;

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
    EndgameProgress? endgames,
    LearningStore? learning,
    this.focus,
    required super.child,
  }) : endgames = endgames ?? EndgameProgress(),
       learning = learning ?? LearningStore();

  /// Cached public player profiles (null in most tests).
  final ProfileStore? profiles;

  /// Reviews downloaded games in the background (null in most tests).
  final BulkReviewer? bulk;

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

  /// Which lesson practice positions are solved.
  final LearningStore learning;

  /// The habit being worked on (null in most tests).
  final FocusStore? focus;

  /// Puzzle Training (Woodpecker method).
  final TrainingController training;

  /// Selected bottom-navigation tab (0 Analyze, 1 Training, 2 History, 3 Insights, 4 Settings, 5 Library).
  final ValueNotifier<int> tab;

  /// The page of the Board section; null is the study board.
  final ValueNotifier<Drill?> drill = ValueNotifier(null);

  /// The page of the Library: the name of one shelf, or null for every
  /// lesson.
  final ValueNotifier<String?> libraryPage = ValueNotifier(null);

  /// True while the analysis is shown over another section. That section
  /// stays as it was underneath, ready to go back to.
  final ValueNotifier<bool> analysing = ValueNotifier(false);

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
    tab: tab,
    sound: sound,
    profiles: profiles,
    bulk: bulk,
    endgames: endgames,
    learning: learning,
    focus: focus,
    child: child,
  );

  /// Shows the analysis board, over the current section if it isn't Analyze.
  void showAnalysis() {
    if (tab.value != 0) analysing.value = true;
  }

  /// Goes to a section, closing any analysis shown over the last one.
  void go(int section) {
    analysing.value = false;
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

  @override
  bool updateShouldNotify(Services old) => false;
}
