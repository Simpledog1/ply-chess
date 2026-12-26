import 'package:flutter/material.dart';

import '../analysis/habits.dart';
import '../analysis/insights.dart';
import '../analysis/insights_controller.dart';
import '../theme/ply_theme.dart';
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
  final _ctl = InsightsController(cache: sharedInsightsCache);
  Listenable? _inputs;

  /// The habit row that is open, and the keys to scroll to a row.
  String? _expanded;
  final _rowKeys = <String, GlobalKey>{};

  /// The report the pinned focus was last checked against.
  Insights? _checked;

  void _refresh() {
    final s = Services.of(context);
    _ctl.refresh(
      s.store.games,
      s.settings.thresholds,
      options: s.settings.classOptions,
      book: s.analysis.book,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inputs != null) return;
    final s = Services.of(context);
    _inputs = Listenable.merge([s.store, s.settings, s.analysis.bookLoaded])
      ..addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    _inputs?.removeListener(_refresh);
    _ctl.dispose();
    super.dispose();
  }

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
        _ctl,
      ]),
      builder: (context, _) {
        final ins = _ctl.insights;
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
        final muted = theme.textTheme.bodySmall?.copyWith(
          color: PlyPalette.of(context).muted,
        );
        final active = s.focus?.active;
        final FocusProgress? progress = active == null
            ? null
            : focusProgress(active, ins.gameHabits);
        const gap = SizedBox(height: Space.md);
        final puzzles = [
          if (s.training.stats.firstExposures.isNotEmpty) ...const [
            gap,
            PuzzleThemesSection(),
          ],
        ];
        final settingUp =
            s.bulk != null && ins.reviewedGames < minGamesForInsights;
        return Scaffold(
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    if (_ctl.working)
                      const LinearProgressIndicator(minHeight: 2),
                    Text(
                      'Insights',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text('What your own reviewed games show.', style: muted),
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
                      ...puzzles,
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
                      SidePair(TrendSection(ins: ins), PhasesSection(ins: ins)),
                      gap,
                      SidePair(
                        WeaknessesSection(ins: ins),
                        LearningSection(ins: ins),
                      ),
                      ...puzzles,
                      if (ins.openingProblems.isNotEmpty) ...[
                        gap,
                        OpeningsSection(ins: ins),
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
          'Insights are built only from your own moves in fully reviewed games '
          'that are saved in local history. To get started:\n'
          '1. Turn on local history in Settings → Profiles & privacy.\n'
          '2. On Analyze, load your games and open one.\n'
          '3. Press Analyse game. Repeat for a few games.',
        ),
        if (hasGames && !hasNames) ...[
          const SizedBox(height: 8),
          Text(
            'Tip: add your usernames in Settings so Ply can detect your colour '
            'automatically.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
