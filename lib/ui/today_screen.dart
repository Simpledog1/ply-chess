import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart' hide Focus;

import '../analysis/habit_copy.dart';
import '../analysis/insights.dart';
import '../analysis/insights_controller.dart' show sharedInsightsCache;
import '../analysis/review.dart';
import '../storage/game_store.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../training/blunder_store.dart';
import '../training/focus_store.dart';
import '../training/habit_deck.dart';
import '../training/remediation.dart' show RemedyKind, remediesFor;
import '../training/today.dart';
import '../training/training_controller.dart';
import 'insights_actions.dart';
import 'insights_charts.dart' show BoardAction, MiniBoard, shortDate;
import 'insights_focus.dart' show RateBars, focusStat;
import 'insights_parts.dart';
import 'insights_setup.dart';
import 'services.dart';

/// Positions in Today's habit drill.
const todayDrillPositions = 5;

/// The first screen: the last game, the habit to work on and what to train
/// today.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.store,
        s.settings,
        s.analysis.bookLoaded,
        s.training,
        s.insights,
        ?s.training.blunders,
        ?s.focus,
        ?s.bulk,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final ins = s.insights.insights;
        final game = latestGame(s.store.games);
        const gap = SizedBox(height: Space.md);
        return Scaffold(
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: insightsPageWidth),
                child: ListView(
                  padding: insightsPagePadding,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Today',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        // Wide windows have it in the rail.
                        if (MediaQuery.sizeOf(context).width < desktopWidth)
                          IconButton(
                            tooltip: 'Settings',
                            onPressed: () => s.go(settingsTab),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                      ],
                    ),
                    gap,
                    if (game != null)
                      _LatestGame(game)
                    else if (s.bulk != null)
                      const InsightsSetupCard(title: 'Get your games')
                    else
                      const _NoGames(),
                    if (game != null && ins != null) ...[gap, _FocusCard(ins)],
                    gap,
                    _TrainingQueue(ins),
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

TextStyle? _muted(BuildContext context) => tabular(
  Theme.of(context).textTheme.bodySmall
      ?.copyWith(color: PlyPalette.of(context).muted),
);

/// Without the downloader: point to the ways to open a game.
class _NoGames extends StatelessWidget {
  const _NoGames();

  @override
  Widget build(BuildContext context) => InsightsSection(
    title: 'No games yet',
    children: [
      Text(
        'Import a PGN, or load your Chess.com or Lichess games on the '
        'analysis board.',
        style: _muted(context),
      ),
      const SizedBox(height: Space.md),
      FilledButton(
        onPressed: () => Services.of(context).go(gamesTab),
        child: const Text('Open Games'),
      ),
    ],
  );
}

// --- the last game ------------------------------------------------------------

class _LatestGame extends StatelessWidget {
  const _LatestGame(this.game);
  final SavedGame game;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final me = game.myColor;
    final review = game.review;
    final reviewed = game.reviewed;
    final a = review == null || !reviewed || me == null
        ? null
        : sharedInsightsCache.get(
            game,
            s.settings.thresholds,
            s.settings.classOptions,
            s.analysis.book,
          );
    // The same moments the game's own review lists.
    final moments = a == null
        ? const <MoveReview>[]
        : criticalMoments([
            for (final m in a.reviews)
              if (m?.mover == me) m,
          ]);
    final accuracy = a == null ? null : summarize(a.reviews, me!).accuracy;
    final focus = s.focus?.active;
    final opponent = game.opponent;
    // The board shows the first key moment, or how the game ended.
    final ply = moments.isEmpty ? game.game.length : moments.first.ply;
    final (result, color) = switch (game.myResult) {
      'win' => ('Won', classColor(context, MoveClass.best)),
      'loss' => ('Lost', classColor(context, MoveClass.blunder)),
      'draw' => ('Draw', classColor(context, MoveClass.forced)),
      _ => (game.game.result, null),
    };
    final d = game.date;
    final facts = [
      if (accuracy != null) '${accuracy.round()}% accuracy',
      if (a != null && !s.settings.hideClassifications)
        plural(moments.length, 'key moment'),
      if (!reviewed) 'Not analysed yet',
      ?game.speed,
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}',
    ].join(' · ');
    final bulk = s.bulk;
    return InsightsSection(
      title: 'Latest game',
      children: [
        Row(
          children: [
            // The button beside it does the same for the keyboard.
            ExcludeSemantics(
              child: HoverRegion(
                builder: (context, hovered) => MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => s.review(game),
                    child: MiniBoard(
                      position: game.game.positionAt(ply),
                      orientation: me ?? Side.white,
                      size: 128,
                      lastMove: game.game.lastMoveAt(ply),
                      active: hovered,
                      actions: const [BoardAction('Review')],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    opponent == null ? game.title : 'vs. $opponent',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (color == null)
                        Text(result, style: theme.textTheme.titleSmall)
                      else
                        _Badge(result, color),
                      Text(facts, style: _muted(context)),
                      if (a != null &&
                          focus != null &&
                          showsHabit(a.habits, focus.habit, focus.key))
                        _Badge(
                          'Focus habit: ${focus.habit.label}',
                          classColor(context, MoveClass.mistake),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  FilledButton(
                    onPressed: () => s.review(game),
                    child: const Text('Review game'),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (bulk != null && bulk.running) ...[
          const SizedBox(height: Space.md),
          BulkProgress(bulk: bulk),
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = badgeColors(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(controlRadius),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// --- the habit ----------------------------------------------------------------

class _FocusCard extends StatelessWidget {
  const _FocusCard(this.ins);
  final Insights ins;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final muted = _muted(context);
    final FocusStore? store = s.focus;
    final active = store?.active;
    final enough = ins.reviewedGames >= minGamesForInsights;
    final stat = enough || active != null ? focusStat(ins, store) : null;
    if (stat == null) {
      return InsightsSection(
        title: 'Habit to work on',
        children: [
          Text(
            enough
                ? 'No habit is clearly worse than your other moves in '
                      '${plural(ins.reviewedGames, 'game')}.'
                : '${ins.reviewedGames} of $minGamesForInsights games '
                      'reviewed. kiv names a habit only after '
                      '$minGamesForInsights.',
            style: muted,
          ),
          if (!enough) ...[
            const SizedBox(height: Space.sm),
            PlyComparisonBar(
              fraction: ins.reviewedGames / minGamesForInsights,
              color: chartColor(context),
            ),
          ],
        ],
      );
    }
    final recent = recentHabit(ins.gameHabits, stat.habit, stat.key);
    return InsightsSection(
      title: active == null ? 'Suggested habit to work on' : 'Your focus habit',
      trailing: TextButton(
        onPressed: () => s.go(insightsTab),
        child: const Text('See in Insights'),
      ),
      children: [
        Text(
          active == null ? habitHeadline(stat) : habitTitle(stat),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Space.md),
        RateBars(
          labelWidth: 96,
          reference: stat.compN == 0 ? null : stat.compRate,
          [
            if (active == null)
              ('All games', stat.rate, p.muted)
            else
              ('When pinned', active.baselineRate, p.muted),
            if (recent.exposed > 0)
              (
                'Last ${plural(recent.games, 'game')}',
                recent.hits / recent.exposed,
                chartColor(context),
              ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          recent.exposed == 0
              ? 'It could not come up in your last '
                    '${plural(recent.games, 'game')}.'
              : 'It went wrong ${recent.hits} of ${recent.exposed} times in '
                    'your last ${plural(recent.games, 'game')}.',
          style: muted,
        ),
        // Follows Your blunders: they share the positions.
        ListenableBuilder(
          listenable: Listenable.merge([s.training.blunders]),
          builder: (context, _) {
            final deck = InsightsActions.deck(s, stat);
            final n = math.min(todayDrillPositions, deck.ready);
            final quickFix = n > 0
                ? null
                : remediesFor(stat.habit)
                      .where((r) => r.kind == RemedyKind.quickFix)
                      .firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    if (n == 0 && !deck.isEmpty) ...[
                      Icon(Icons.check_circle, size: 18, color: p.green),
                      const SizedBox(width: Space.sm),
                    ],
                    Expanded(child: Text(deckLine(deck, DateTime.now()))),
                  ],
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.xs,
                  children: [
                    if (active == null && store != null)
                      OutlinedButton(
                        onPressed: () => store.start(stat, ins.reviewedGames),
                        child: const Text('Pin this habit'),
                      ),
                    if (n > 0 || deck.resting.isNotEmpty)
                      OutlinedButton(
                        onPressed: () => InsightsActions.drill(
                          context,
                          stat,
                          limit: todayDrillPositions,
                        ),
                        child: Text(
                          n > 0
                              ? 'Do ${plural(n, 'habit drill')}'
                              : 'Practise anyway',
                        ),
                      ),
                    if (quickFix != null)
                      OutlinedButton(
                        onPressed: () =>
                            InsightsActions.remedy(context, stat, quickFix),
                        child: Text(quickFix.label),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// What a habit's positions are waiting for, in one line.
String deckLine(HabitDeck deck, DateTime now) {
  if (deck.isEmpty) return 'No positions to drill in your reviewed games yet.';
  if (deck.ready > 0) {
    return [
      if (deck.retry.isNotEmpty) '${deck.retry.length} to retry',
      if (deck.fresh.isNotEmpty) '${deck.fresh.length} new',
      if (deck.review.isNotEmpty) '${deck.review.length} due again',
      if (deck.resting.isNotEmpty) '${deck.resting.length} resting',
      if (deck.known > 0) '${deck.known} known',
    ].join(' · ');
  }
  final next = deck.next;
  if (next == null) return 'All caught up until your next games';
  final day = sameDay(next, now)
      ? 'later today'
      : sameDay(next, DateTime(now.year, now.month, now.day + 1))
      ? 'tomorrow'
      : shortDate(next.toLocal());
  return 'All caught up · next one $day';
}

// --- the training queue -------------------------------------------------------

class _TrainingQueue extends StatelessWidget {
  const _TrainingQueue(this.ins);
  final Insights? ins;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final t = s.training;
    final BlunderStore? blunders = t.blunders;
    final due = blunders?.today.length ?? 0;
    final solved = blunders?.doneToday ?? 0;
    // What is left is capped so that both make up the day's queue.
    final queue = due + solved;
    final c = t.active;
    final cycle = c?.currentCycle;
    final block = c == null ? null : woodpeckerToday(c, DateTime.now());
    final leak = ins == null ? null : openingLeak(ins!.gameHabits);
    // Half a minute a puzzle.
    final minutes = ((due + (block?.left ?? 0)) / 2).ceil();
    return InsightsSection(
      title: 'Today\'s training',
      trailing: minutes == 0
          ? null
          : Text('About $minutes min', style: _muted(context)),
      children: [
        if (blunders != null && (blunders.length > 0 || solved > 0))
          _Task(
            title: 'Your blunders',
            detail: due == 0
                ? solved == 0
                      ? 'Nothing due today.'
                      : 'Done for today: $solved solved.'
                : '$solved of $queue solved today',
            // With nothing due there is nothing to measure.
            progress: queue == 0 ? null : solved / queue,
            done: due == 0,
            action: solved == 0 ? 'Start' : 'Continue',
            onTap: due == 0
                ? null
                : () {
                    t.startBlunders();
                    s.openTraining(TrainingPage.blunders);
                  },
          ),
        if (cycle != null)
          _Task(
            title: 'Woodpecker cycle ${cycle.number}',
            detail: [
              '${cycle.done} of ${cycle.order.length} puzzles',
              block!.left == 0
                  ? 'today\'s ${block.done} done'
                  : block.done == 0
                  ? '${block.left} for today'
                  : '${block.left} left today',
            ].join(' · '),
            progress: cycle.done / cycle.order.length,
            done: block.left == 0,
            action: 'Continue',
            onTap: () {
              // A puzzle already on the board stays as it is.
              if (t.session?.kind != SessionKind.collection) t.nextInCycle();
              s.openTraining();
            },
          )
        else
          _Task(
            title: 'Woodpecker puzzles',
            detail: c != null
                ? 'Cycle ${c.cycles.last.number} is finished. See how it went '
                      'and start the next one.'
                : t.profile == null
                ? 'Solve one set of puzzles three times, faster each time.'
                : 'Choose your next set of puzzles.',
            action: t.profile == null ? 'Set up' : 'Continue',
            onTap: s.openTraining,
          ),
        if (leak != null)
          _Task(
            title:
                'Opening: ${leak.key.split('|').last} as '
                '${leak.key.split('|').first}',
            detail:
                'Your first moves out of theory went wrong in ${leak.games} '
                'of your last ${math.min(openingLeakGames, ins!.reviewedGames)} games.',
            action: 'Practise',
            onTap: () => s.openTraining(
              TrainingPage.openings,
              InsightsActions.openingFocusOf(leak),
            ),
          ),
      ],
    );
  }
}

/// One line of the checklist: what to do, how far it is, and its button.
class _Task extends StatelessWidget {
  const _Task({
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
    this.done = false,
    this.progress,
  });
  final String title, detail, action;
  final VoidCallback? onTap;
  final bool done;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return Column(
      children: [
        const Hairline(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(
            children: [
              Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 20,
                color: done ? classColor(context, MoveClass.best) : p.muted,
                semanticLabel: done ? 'Done' : 'To do',
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(detail, style: _muted(context)),
                    if (progress != null) ...[
                      const SizedBox(height: Space.sm),
                      PlyComparisonBar(
                        fraction: progress!,
                        color: chartColor(context),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: Space.lg),
              // As wide with a short label or no button, so that the bars of
              // all lines end at the same place.
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 84),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: !done
                      ? OutlinedButton(onPressed: onTap, child: Text(action))
                      // Done for today, but more is allowed.
                      : onTap != null
                      ? TextButton(onPressed: onTap, child: Text(action))
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
