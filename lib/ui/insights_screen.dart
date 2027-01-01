import 'package:flutter/material.dart';

import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';
import '../training/focus_store.dart';
import 'insights_cards.dart';
import 'insights_focus.dart';
import 'insights_habits.dart';
import 'insights_overview.dart';
import 'insights_parts.dart';
import 'insights_setup.dart';
import 'services.dart';

/// What the player's own reviewed games show: the habit to work on, the
/// habits found, then the figures behind them.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  /// The habit row that is open, and the keys to scroll to a row.
  String? _expanded;
  final _rowKeys = <String, GlobalKey>{};

  /// The report the pinned focus was last checked against.
  Insights? _checked;

  void _toggle(String key) =>
      setState(() => _expanded = _expanded == key ? null : key);

  /// Opens a habit's row and scrolls to it.
  void _review(HabitStat s) {
    final key = habitKeyOf(s);
    setState(() => _expanded = key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _rowKeys[key]?.currentContext;
      if (c != null && c.mounted) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 200),
          alignment: 0.1,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.store,
        s.settings,
        s.analysis.bookLoaded,
        s.training.store,
        ?s.training.blunders,
        s.insights,
      ]),
      builder: (context, _) {
        final ins = s.insights.insights;
        if (ins == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // A new report: see whether the pinned habit has moved.
        if (!identical(ins, _checked)) {
          _checked = ins;
          s.training.gameWeaknesses = ins.recurringWeaknesses;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => s.focus?.refresh(ins.gameHabits),
          );
        }
        final theme = Theme.of(context);
        final active = s.focus?.active;
        final FocusProgress? progress = active == null
            ? null
            : focusProgress(active, ins.gameHabits);
        const gap = SizedBox(height: Space.md);
        final puzzles = s.training.stats.firstExposures.isEmpty
            ? null
            : const PuzzleThemesSection();
        final openings = ins.openingProblems.isEmpty
            ? null
            : OpeningsSection(ins: ins);
        final settingUp =
            s.bulk != null && ins.reviewedGames < minGamesForInsights;
        return SoftCorners(
          child: Scaffold(
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: insightsPageWidth,
                  ),
                  // Not a lazy list: charts would draw themselves again each time
                  // they scroll back into view.
                  child: SingleChildScrollView(
                    padding: insightsPagePadding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (s.insights.working)
                          const LinearProgressIndicator(minHeight: 2),
                        Text(
                          'Insights',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        gap,
                        if (s.bulk != null)
                          if (settingUp)
                            const InsightsSetupCard()
                          else
                            InsightsUpdateRow(
                              reviewedGames: ins.reviewedGames,
                              clockNote:
                                  ins.reviewedGames > 0 && ins.clockGames == 0,
                            ),
                        if (s.bulk != null &&
                            (settingUp || s.settings.profile != null))
                          gap,
                        if (ins.reviewedGames == 0) ...[
                          if (s.bulk == null) ...[
                            _EmptyInsights(
                              hasGames: s.store.games.isNotEmpty,
                              hasNames: s.settings.myNames.isNotEmpty,
                            ),
                            gap,
                          ],
                          const PinnedSection(),
                          if (puzzles != null) ...[gap, puzzles],
                        ] else ...[
                          FocusHero(
                            ins: ins,
                            focus: s.focus,
                            progress: progress,
                            onReview: _review,
                          ),
                          gap,
                          if (ins.reviewedGames >= minGamesForInsights) ...[
                            HabitsSection(
                              ins: ins,
                              focus: s.focus,
                              expanded: _expanded,
                              onToggle: _toggle,
                              rowKeys: _rowKeys,
                            ),
                            gap,
                          ],
                          OverviewCards(ins: ins),
                          gap,
                          SidePair(
                            TrendSection(ins: ins),
                            PhasesSection(ins: ins),
                          ),
                          gap,
                          SidePair(
                            WeaknessesSection(ins: ins),
                            LearningSection(ins: ins),
                          ),
                          if (puzzles != null && openings != null) ...[
                            gap,
                            SidePair(puzzles, openings),
                          ] else if (puzzles ?? openings case final one?) ...[
                            gap,
                            one,
                          ],
                          gap,
                          MissedTacticsSection(ins: ins),
                          gap,
                          const PinnedSection(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyInsights extends StatelessWidget {
  const _EmptyInsights({required this.hasGames, required this.hasNames});
  final bool hasGames, hasNames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InsightsSection(
      title: 'No reviewed games yet',
      children: [
        const Text(
          'Insights come from your own moves in reviewed games saved on this '
          'PC (see Settings → Profiles & privacy).\n'
          '1. On the analysis board, load your games and open one.\n'
          '2. Press Analyse game. Repeat for a few games.',
        ),
        if (hasGames && !hasNames) ...[
          const SizedBox(height: 8),
          Text(
            'Tip: add your usernames in Settings so kiv can detect your colour '
            'automatically.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
