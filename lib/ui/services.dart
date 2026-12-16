import 'package:flutter/widgets.dart';

import '../analysis/bulk_review.dart';
import '../audio/sound_service.dart';
import '../engine/engine_service.dart';
import '../online/games_browser.dart';
import '../online/profiles.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import '../training/coordinates.dart';
import '../training/training_controller.dart';
import 'analysis_controller.dart';

const trainingTab = 1;
const boardTab = 6;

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
    required super.child,
  });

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

  /// Puzzle Training (Woodpecker method).
  final TrainingController training;

  /// Selected bottom-navigation tab (0 Analyze, 1 Training, 2 History, 3 Insights, 4 Settings, 5 Library).
  final ValueNotifier<int> tab;

  /// The page of the Board section; null is the study board.
  final ValueNotifier<Drill?> drill = ValueNotifier(null);

  /// True while the analysis is shown over another section. That section
  /// stays as it was underneath, ready to go back to.
  final ValueNotifier<bool> analysing = ValueNotifier(false);

  /// Shows the analysis board, over the current section if it isn't Analyze.
  void showAnalysis() {
    if (tab.value != 0) analysing.value = true;
  }

  /// Goes to a section, closing any analysis shown over the last one.
  void go(int section) {
    analysing.value = false;
    tab.value = section;
  }

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>()!;

  /// Shows one page of the Training section.
  void openTraining([TrainingPage page = TrainingPage.puzzles]) {
    training.page.value = page;
    go(trainingTab);
  }

  /// Shows one page of the Board section.
  void openBoard([Drill? page]) {
    drill.value = page;
    go(boardTab);
  }

  /// Opens a saved game on the analysis board.
  void open(SavedGame g, {int atPly = 0}) {
    analysis.loadSaved(g, atPly: atPly);
    showAnalysis();
  }

  @override
  bool updateShouldNotify(Services old) => false;
}
