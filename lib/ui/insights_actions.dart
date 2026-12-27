import 'package:dartchess/dartchess.dart' show Chess, Setup, Side;
import 'package:flutter/material.dart';

import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../training/remediation.dart';
import '../training/recommender.dart' show weakThemes;
import '../training/training_controller.dart';
import '../training/weakness_themes.dart';
import 'habit_drill_screen.dart';
import 'services.dart';
import 'training/training_screen.dart' show openCustomCollection;

/// Positions in one "5-minute" drill.
const fixDrillPositions = 8;

/// What the buttons of the Insights screen do: they open a drill or a trainer
/// built from the player's own games.
abstract final class InsightsActions {
  static void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// The positions where [stat] fired, ready to drill.
  static List<HabitPosition> positions(
    Services s,
    HabitStat stat, {
    int limit = 12,
  }) => habitPositions(stat, s.store.games, limit: limit);

  /// Drills the positions where [stat] fired (a 5-minute set by default).
  static void drill(
    BuildContext context,
    HabitStat stat, {
    int limit = fixDrillPositions,
  }) {
    final s = Services.of(context);
    final list = positions(s, stat, limit: limit);
    if (list.isEmpty) {
      _say(context, 'These positions are no longer in your saved games.');
      return;
    }
    openHabitDrill(context, list);
  }

  /// Opens a custom puzzle collection on [themes], narrowed to the ones that
  /// go badly in puzzles when the library has enough of those.
  static void trainThemes(BuildContext context, Set<String> themes) {
    final s = Services.of(context);
    final t = s.training;
    final prof = t.profile;
    if (prof == null || !prof.calibrated) {
      _say(
        context,
        'Set up Puzzle Training first, then come back and press Train this.',
      );
      s.openTraining();
      return;
    }
    if (t.active != null) {
      _say(
        context,
        'Finish your current collection in Train before starting another.',
      );
      s.openTraining();
      return;
    }
    var criteria = criteriaForThemes(themes, prof.estimate);
    final weak = weakThemes(
      t.stats.firstExposures,
      config: t.config,
    ).toSet().intersection(themes);
    if (weak.isNotEmpty) {
      final narrow = criteria.copyWith(themes: weak);
      if (t.countMatching(narrow) >= narrow.size) criteria = narrow;
    }
    openCustomCollection(context, initial: criteria, onCreated: s.openTraining);
  }

  /// Drills [missed] tactics: all of the player's, or one.
  static void drillTactics(BuildContext context, List<MyMove> missed) {
    final list = missedTacticPositions([
      for (final m in missed) (m.game, m.review.ply),
    ]);
    if (list.isEmpty) {
      _say(context, 'No missed tactic has a better move saved to drill.');
      return;
    }
    openHabitDrill(context, list);
  }

  /// Opens the game at the move where [stat] fired for the first time.
  static void open(BuildContext context, String gameId, int ply) {
    final s = Services.of(context);
    final g = s.store.byId(gameId);
    if (g != null) s.open(g, atPly: ply);
  }

  /// The colour and opening a habit's Opening Trainer link starts on.
  static OpeningFocus? openingFocusOf(HabitStat stat) {
    final k = OpeningFocus.fromKey(stat.key);
    if (k != null) return k;
    return switch (stat.key) {
      'White' => const OpeningFocus(Side.white),
      'Black' => const OpeningFocus(Side.black),
      _ => null,
    };
  }

  /// Runs one of [remediesFor]'s trainings for [stat].
  static void remedy(BuildContext context, HabitStat stat, Remedy r) {
    final s = Services.of(context);
    switch (r.kind) {
      case RemedyKind.ownDrill:
        drill(context, stat);
      case RemedyKind.quickFix:
        final t = s.training;
        if (!t.catalogue.loaded) {
          _say(context, 'The puzzle library is still loading.');
          return;
        }
        final puzzles = quickFixPuzzles(
          t.catalogue.all,
          stat.habit,
          key: stat.key,
          rating: quickFixRating(t.profile, s.store.games),
        );
        if (puzzles.isEmpty || !t.startQuickFix(puzzles)) {
          _say(context, 'The puzzle library has nothing for this habit yet.');
          return;
        }
        s.openTraining();
      case RemedyKind.openingTrainer:
        s.openTraining(TrainingPage.openings, openingFocusOf(stat));
      case RemedyKind.endgameDrill:
        final first = positions(s, stat, limit: 1).firstOrNull;
        final pos = first == null
            ? null
            : Chess.fromSetup(Setup.parseFen(first.fen));
        final d = pos == null ? null : endgameDrillFor(pos, s.endgames);
        s.openTraining(TrainingPage.endgames, null, d?.id);
    }
  }
}
