import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side, Square;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../analysis/habit_copy.dart' show plural;
import '../../analysis/review.dart';
import '../../audio/sounds.dart';
import '../../chess/chess_game.dart';
import '../../training/custom_collection.dart';
import '../../training/leech.dart';
import '../../training/puzzle.dart';
import '../../online/online_games.dart' show ChessSite, profileKey;
import '../../training/remediation.dart' show HabitPosition, recentRating;
import '../../training/today.dart' show woodpeckerPace;
import '../../training/puzzle_solver.dart';
import '../../training/recommender.dart';
import '../../training/training_controller.dart';
import '../../training/training_stats.dart';
import '../../training/training_store.dart';
import '../board/feedback_board.dart';
import '../dates.dart';
import '../endgame_screen.dart';
import '../habit_drill_screen.dart';
import '../import_export.dart' show snackKnown;
import '../insights_parts.dart' show Hairline, insightsPageWidth;
import '../opening_trainer_screen.dart';
import '../services.dart';
import '../shortcuts.dart';
import '../../theme/ply_data_viz.dart';
import '../../theme/ply_theme.dart';
import '../../theme/widgets.dart';
import 'game_context_card.dart';

part 'training_progress.dart';
part 'training_solve.dart';
part 'training_results.dart';
part 'training_dialogs.dart';
part 'training_custom.dart';

/// Rebuilds every Training widget that calls [_watch] when training state
/// changes (const widgets included), like the analysis screen does.
class _Scope extends InheritedNotifier<TrainingController> {
  const _Scope({required super.notifier, required super.child});
}

TrainingController _watch(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<_Scope>();
  return Services.of(context).training;
}

String _pct(double? v) => v == null ? '–' : '${v.round()}%';

String _time(Duration? d) {
  if (d == null) return '–';
  final s = d.inSeconds;
  return s < 60 ? '$s s' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Puzzle Training (Woodpecker method): set-up, calibration, collections,
/// the solving screen and results. Picks the right view from the
/// controller's state, so training resumes where it stopped.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  /// After a collection is completed: the user chose to plan the next one.
  bool _planning = false;

  /// The player is starting another collection while one is open.
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final t = Services.of(context).training;
    return _Scope(
      notifier: t,
      child: ListenableBuilder(
        listenable: Listenable.merge([t, t.page, ?t.blunders]),
        builder: (context, _) {
          final page = t.page.value;
          if (page == TrainingPage.openings) {
            return OpeningTrainerScreen(
              key: ValueKey(t.linkSerial),
              focus: t.openingFocus,
            );
          }
          if (page == TrainingPage.endgames) {
            return EndgameScreen(
              key: ValueKey(t.linkSerial),
              initial: t.endgameDrill,
            );
          }
          if (!t.catalogue.loaded) {
            return const Center(child: CircularProgressIndicator());
          }
          final blunderPage = page == TrainingPage.blunders;
          final session = t.session;
          if (session != null &&
              (session.kind == SessionKind.blunder) == blunderPage) {
            return const _SolveView();
          }
          if (blunderPage) {
            return _Page(
              title: 'Your blunders',
              subtitle: 'Positions from your own games, to solve again.',
              child:
                  (t.blunders?.length ?? 0) + (t.blunders?.habitLength ?? 0) > 0
                  ? Column(
                      children: [
                        if ((t.blunders?.length ?? 0) > 0) const _BlunderCard(),
                        if ((t.blunders?.habitLength ?? 0) > 0)
                          const _HabitQueueCard(),
                      ],
                    )
                  : const _Note(
                      icon: Icons.psychology_alt_outlined,
                      title: 'No blunders yet',
                      text:
                          'Analyse one of your games. Mistakes worth another '
                          'try show up here.',
                    ),
            );
          }
          final p = t.profile;
          final Widget body;
          // Set-up and the collection builder have two columns.
          var wide = false;
          if (t.store.loadError != null && p == null) {
            body = _Note(
              icon: Icons.error_outline,
              title: 'Training data could not be read',
              text: t.store.loadError!,
            );
          } else if (p == null) {
            body = const _Setup();
            wide = true;
          } else if (!p.calibrated) {
            body = const _CalibrationIntro();
          } else {
            final a = t.active;
            final last = t.store.collections.isEmpty
                ? null
                : t.store.collections.last;
            if (a == null) {
              body = last?.status == CollectionStatus.completed && !_planning
                  ? _CollectionResults(
                      last!,
                      onPlan: () => setState(() => _planning = true),
                    )
                  : _NewCollection(onCreated: () => _planning = false);
              wide = body is _NewCollection;
            } else {
              wide = _adding;
              body = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CollectionBar(
                    open: t.openCollections,
                    current: a,
                    adding: _adding,
                    onSelect: (c) {
                      setState(() => _adding = false);
                      unawaited(t.selectCollection(c.id));
                    },
                    onNew: () => setState(() => _adding = true),
                  ),
                  const SizedBox(height: 12),
                  if (_adding)
                    _NewCollection(
                      onCreated: () => setState(() => _adding = false),
                    )
                  else if (a.currentCycle == null)
                    _CycleResults(a, a.cycles.last)
                  else
                    _Dashboard(a),
                ],
              );
            }
          }
          return _Page(
            title: 'Puzzle Training',
            subtitle: 'Woodpecker method · three cycles',
            tools: true,
            wide: wide,
            child: body,
          );
        },
      ),
    );
  }
}

/// The collections being worked on side by side: pick one to carry on with,
/// or start another.
class _CollectionBar extends StatelessWidget {
  const _CollectionBar({
    required this.open,
    required this.current,
    required this.adding,
    required this.onSelect,
    required this.onNew,
  });
  final List<TrainingCollection> open;
  final TrainingCollection current;
  final bool adding;
  final ValueChanged<TrainingCollection> onSelect;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final c in open)
          ChoiceChip(
            key: Key('collection-${c.id}'),
            label: Text(
              [
                'Collection ${c.number}',
                if (c.currentCycle case final cycle?)
                  // Without the cycle, it fits a phone at large text.
                  '${crowded(context) ? '' : 'cycle ${cycle.number}, '}'
                      '${cycle.done}/${c.size}',
              ].join(' · '),
            ),
            selected: !adding && c.id == current.id,
            onSelected: (_) => onSelect(c),
          ),
        ActionChip(
          key: const Key('collection-new'),
          avatar: const Icon(Icons.add, size: 18),
          label: const Text('New collection'),
          onPressed: adding ? null : onNew,
        ),
      ],
    );
  }
}

/// The player's own blunders, offered above the collections.
class _BlunderCard extends StatelessWidget {
  const _BlunderCard();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final blunders = t.blunders!;
    final due = blunders.due.length;
    final today = blunders.today.length;
    final next = blunders.nextDue;
    return _Card(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.psychology_alt_outlined),
        title: Text(
          today > 0
              ? '$today to solve today'
              : due > 0
              ? 'Today\'s ${blunders.doneToday} are done'
              : 'All done for now',
        ),
        subtitle: Text(
          today > 0
              ? 'Of ${plural(blunders.length, 'position')} in all'
              : due > 0
              ? '$due more are waiting'
              : 'The next one comes back on ${fullDate(next!)}',
        ),
        trailing: Hotkeys(
          bindings: () => onwardKeys(
            due > 0 ? () => t.startBlunders(more: today == 0) : null,
          ),
          child: FilledButton(
            onPressed: due > 0 ? () => t.startBlunders(more: today == 0) : null,
            child: Text(today == 0 && due > 0 ? 'Practise more' : 'Practise'),
          ),
        ),
      ),
    );
  }
}

/// Habit-drill positions that are no blunders, brought back until they stick.
class _HabitQueueCard extends StatelessWidget {
  const _HabitQueueCard();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final blunders = t.blunders!;
    final due = [
      for (final b in blunders.dueHabit)
        ?HabitPosition.fromBlunder(b.puzzle, b.played, b.habit!),
    ];
    return _Card(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.track_changes),
        title: const Text('Habit positions'),
        subtitle: Text(
          due.isNotEmpty
              ? '${due.length} of ${blunders.habitLength} other positions '
                    'from your habit drills, to try again.'
              : 'All ${blunders.habitLength} done for now.',
        ),
        trailing: FilledButton(
          onPressed: due.isEmpty ? null : () => openHabitDrill(context, due),
          child: const Text('Practise'),
        ),
      ),
    );
  }
}

/// A centred, scrolling page with a heading.
class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.subtitle,
    required this.child,
    this.tools = false,
    this.wide = false,
  });
  final String title;
  final String subtitle;
  final Widget child;

  /// Whether to offer puzzle downloads and training settings.
  final bool tools;

  /// As wide as Today and Insights, for a page with two columns.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final page = Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide ? insightsPageWidth : 940,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (tools && t.profile != null) ...[
                      IconButton(
                        tooltip: 'Download or import puzzles',
                        onPressed: () => showPuzzleDownloads(context),
                        icon: const Icon(Icons.cloud_download_outlined),
                      ),
                      IconButton(
                        tooltip: 'Training settings',
                        onPressed: () => showTrainingSettings(context),
                        icon: const Icon(Icons.tune),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                child,
              ],
            ),
          ),
        ),
      ),
    );
    return wide ? SoftCorners(child: page) : page;
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.accent, this.gap = Space.md});
  final Widget child;

  /// The room below; none inside a [SidePair].
  final double gap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final bar = accent;
    // A Material (not a coloured box) so list tiles show hover and ripples.
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Material(
        color: p.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PlyCorners.of(context).panel),
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Space.lg),
          decoration: bar == null
              ? null
              : BoxDecoration(
                  border: Border(left: BorderSide(color: bar, width: 3)),
                ),
          child: child,
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                Text(text, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled number for stat rows.
class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: p.muted),
          ),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }
}

// --- set-up -----------------------------------------------------------------

class _Setup extends StatefulWidget {
  const _Setup();

  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  RatingSource _source = RatingSource.none;
  final _rating = TextEditingController();
  int _size = 100;
  WrongMoveBehavior _wrong = WrongMoveBehavior.retry;
  bool _hints = true;

  @override
  void dispose() {
    _rating.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final rating = int.tryParse(_rating.text.trim());
    final needsRating = _source != RatingSource.none;
    final ratingOk =
        !needsRating || (rating != null && rating >= 100 && rating <= 3500);
    final known = _knownRating(context);
    return SidePair(
      _HowItWorks(size: _size),
      flexA: 42,
      flexB: 58,
      _Card(
        gap: 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your rating (optional)', style: theme.textTheme.titleSmall),
            Text(
              'Used only as a starting point; a short calibration refines it.',
              style: muted,
            ),
            const SizedBox(height: Space.sm),
            DropdownButtonFormField<RatingSource>(
              key: ValueKey(_source),
              initialValue: _source,
              isExpanded: true,
              borderRadius: BorderRadius.circular(
                PlyCorners.of(context).control,
              ),
              // Grows with the text instead of cutting it off.
              itemHeight: null,
              style: theme.textTheme.bodyMedium,
              onChanged: (v) => setState(() => _source = v ?? _source),
              items: [
                for (final s in RatingSource.values)
                  DropdownMenuItem(value: s, child: Text(s.label)),
              ],
            ),
            if (needsRating) ...[
              const SizedBox(height: Space.sm),
              TextField(
                controller: _rating,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: 'e.g. 1500',
                  errorText: _rating.text.isNotEmpty && !ratingOk
                      ? '100–3500'
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ] else if (known != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: linkButton(context).copyWith(
                    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  ),
                  onPressed: () => setState(() {
                    _source = known.$1;
                    _rating.text = '${known.$2}';
                  }),
                  child: Text('Use my ${known.$1.label} rating (${known.$2})'),
                ),
              ),
            const SizedBox(height: Space.lg),
            Text('Collection size', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.sm),
            _SizePicker(
              value: _size,
              onChanged: (v) => setState(() => _size = v),
            ),
            const SizedBox(height: Space.lg),
            Text('After a wrong move', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.xs),
            _WrongMovePicker(
              value: _wrong,
              onChanged: (v) => setState(() => _wrong = v),
            ),
            const SizedBox(height: Space.md),
            const Hairline(),
            const SizedBox(height: Space.xs),
            _HintsSwitch(
              value: _hints,
              onChanged: (v) => setState(() => _hints = v),
            ),
            const SizedBox(height: Space.md),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: !ratingOk
                    ? null
                    : () => t.createProfile(
                        source: _source,
                        rating: needsRating ? rating : null,
                        size: _size,
                        wrongMove: _wrong,
                        hints: _hints,
                      ),
                icon: const Icon(Icons.arrow_forward),
                iconAlignment: IconAlignment.end,
                // Opens the level test, which can still be skipped there.
                label: const Text('Find my level'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The chosen account's rating, from its games saved on this PC.
  (RatingSource, int)? _knownRating(BuildContext context) {
    final s = Services.of(context);
    final profile = s.settings.profile;
    if (profile == null) return null;
    final key = profileKey(profile.site, profile.username);
    final rating = recentRating(s.store.games.where((g) => g.profile == key));
    if (rating == null || rating < 100 || rating > 3500) return null;
    return (
      switch (profile.site) {
        ChessSite.lichess => RatingSource.lichess,
        ChessSite.chessCom => RatingSource.chessCom,
      },
      rating,
    );
  }
}

/// `~8–15 min/day`.
String _paceLine(int size) {
  final pace = woodpeckerPace(size);
  return '~${pace.from}–${pace.to} min/day';
}

/// The three cycles as a timeline, and what they ask for.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.size});
  final int size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final tint = accentTint(context);
    final pace = woodpeckerPace(size);
    final steps = [
      ('Cycle 1', 'kiv picks $size puzzles at your level. Solve them all.'),
      ('Cycle 2', 'Solve the same set again, faster this time.'),
      (
        'Cycle 3',
        'Solve it a third time. kiv then builds the next set from your '
            'results.',
      ),
    ];
    return _Card(
      gap: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('How it works', style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.sm),
          const Align(
            alignment: Alignment.centerLeft,
            child: PlyPill('Lichess puzzles · offline · saved on this PC'),
          ),
          const SizedBox(height: Space.lg),
          for (final (i, (title, text)) in steps.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      Container(
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        padding: const EdgeInsets.all(5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.fill,
                          shape: BoxShape.circle,
                          border: Border.all(color: tint.edge),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: tint.ink,
                          ),
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(child: Container(width: 2, color: p.line)),
                    ],
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 4,
                        bottom: i < steps.length - 1 ? Space.xl : 0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(text, style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.lg),
          const Hairline(),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule, size: 18, color: p.muted),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_paceLine(size), style: theme.textTheme.titleSmall),
                    Text(
                      'At ${pace.to} puzzles a day, cycle 1 takes about '
                      '${pace.days} days.',
                      style: muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SizePicker extends StatelessWidget {
  const _SizePicker({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => PlySegments<int>(
    segments: const [
      (50, '50 puzzles', null),
      (100, '100 puzzles', 'recommended'),
      (200, '200 puzzles', null),
    ],
    selected: value,
    onSelected: onChanged,
  );
}

class _WrongMovePicker extends StatelessWidget {
  const _WrongMovePicker({required this.value, required this.onChanged});
  final WrongMoveBehavior value;
  final ValueChanged<WrongMoveBehavior> onChanged;

  @override
  Widget build(BuildContext context) {
    final tint = accentTint(context);
    Widget option(WrongMoveBehavior v, String title, String text) {
      final on = v == value;
      // A Material of its own, so the tint does not hide the ripple.
      return Material(
        color: on ? tint.fill : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PlyCorners.of(context).tile),
          side: BorderSide(
            color: on ? tint.edge.withValues(alpha: 0.6) : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: MergeSemantics(
          child: InkWell(
            // The radio button itself takes the keyboard focus.
            canRequestFocus: false,
            onTap: () => onChanged(v),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 6, Space.sm, 6),
              // No ListTile: it reports too little height to the card beside
              // this one when its text breaks.
              child: Row(
                children: [
                  Radio<WrongMoveBehavior>(value: v),
                  const SizedBox(width: Space.xs),
                  Expanded(child: _Described(title, text)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return RadioGroup<WrongMoveBehavior>(
      groupValue: value,
      onChanged: (v) => onChanged(v ?? value),
      child: Column(
        spacing: Space.xs,
        children: [
          option(
            WrongMoveBehavior.retry,
            'Let me try again (recommended)',
            'The mistake is counted; the puzzle stays open.',
          ),
          option(
            WrongMoveBehavior.reveal,
            'Show the solution',
            'The puzzle ends and counts as not solved.',
          ),
        ],
      ),
    );
  }
}

/// A setting's name over its muted explanation.
class _Described extends StatelessWidget {
  const _Described(this.title, this.text);
  final String title, text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.bodyLarge),
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// "Allow hints" with its switch close by, not at the far edge of the card.
class _HintsSwitch extends StatelessWidget {
  const _HintsSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 82,
        child: MergeSemantics(
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(PlyCorners.of(context).control),
            onTap: () => onChanged(!value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Expanded(
                    child: _Described(
                      'Allow hints',
                      'Theme, then the piece to move, then the move. A puzzle '
                          'solved with a hint does not count as solved first '
                          'try.',
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Switch(value: value, onChanged: onChanged),
                ],
              ),
            ),
          ),
        ),
      ),
      if (MediaQuery.sizeOf(context).width >= desktopWidth)
        const Spacer(flex: 18),
    ],
  );
}

class _CalibrationIntro extends StatelessWidget {
  const _CalibrationIntro();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = t.profile!;
    final done = p.calibration.length;
    final total = t.config.calibrationLength;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Find your level', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '$total quick puzzles. Each one adapts to how you did on the '
            'last, so kiv can choose puzzles that are challenging but '
            'solvable. Take your time; there is no clock pressure.\n'
            'Starting estimate: about ${p.estimate.round()} '
            '(confidence: ${confidenceLabel(p.deviation)}).',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Hotkeys(
                bindings: () => onwardKeys(t.nextCalibration),
                child: FilledButton.icon(
                  onPressed: t.nextCalibration,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(
                    done == 0
                        ? 'Start calibration'
                        : 'Continue calibration ($done of $total)',
                  ),
                ),
              ),
              TextButton(
                onPressed: t.skipCalibration,
                child: const Text('Skip, use my starting estimate'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --- planning a collection ---------------------------------------------------

class _NewCollection extends StatefulWidget {
  const _NewCollection({required this.onCreated});
  final VoidCallback onCreated;

  @override
  State<_NewCollection> createState() => _NewCollectionState();
}

class _NewCollectionState extends State<_NewCollection> {
  int? _size;
  bool _reuse = false;

  /// Themes the player added: empty means the usual broad mix.
  final Set<String> _themes = {};
  final _seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
  Object? _plan;
  String _planKey = '';
  bool _busy = false;

  Future<void> _editThemes(TrainingController t) async {
    final chosen = await chooseThemes(
      context,
      offered: offeredThemes(t.catalogue.all),
      chosen: _themes,
    );
    if (chosen == null || !mounted) return;
    setState(
      () => _themes
        ..clear()
        ..addAll(chosen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final prof = t.profile!;
    final size = _size ?? prof.preferredSize;
    final key =
        '$size $_reuse ${t.catalogue.size} ${t.store.collections.length} '
        '${(_themes.toList()..sort()).join(',')}';
    if (key != _planKey) {
      _planKey = key;
      _plan = _themes.isEmpty
          ? t.planCollection(size, allowReuse: _reuse, seed: _seed)
          : t.planThemes(_themes, size: size, allowReuse: _reuse, seed: _seed);
    }
    final plan = _plan;
    final adj = t.nextAdjustment;
    final confidence = confidenceLabel(prof.deviation);
    final config = _Card(
      gap: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.store.collections.isEmpty
                ? 'Your first collection'
                : 'Next collection',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Puzzle level: about ${prof.estimate.round()}',
                style: muted,
              ),
              PlyPill(
                '${confidence[0].toUpperCase()}${confidence.substring(1)} '
                'confidence',
              ),
            ],
          ),
          if (adj.reason.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(adj.reason, style: muted),
          ],
          const SizedBox(height: Space.md),
          _SizePicker(value: size, onChanged: (v) => setState(() => _size = v)),
          const SizedBox(height: Space.md),
          _ThemeChoice(
            chosen: _themes,
            onAdd: () => _editThemes(t),
            onRemove: (th) => setState(() => _themes.remove(th)),
            onCustom: () =>
                openCustomCollection(context, onCreated: widget.onCreated),
          ),
          if (plan is CollectionPlan) ...[
            const SizedBox(height: Space.md),
            _PlanPreview(plan, chosen: _themes),
          ],
        ],
      ),
    );
    final library = Text(
      'Library: ${_thousands(t.catalogue.size)} puzzles · '
      '${_thousands(t.catalogue.userSize)} downloaded or imported',
      style: muted,
    );
    final summary = _Card(
      gap: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Beside a taller card, the button stays at the foot of this one.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (plan is CollectionPlan) ...[
            _CycleSummary(plan, library: library),
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          if (size != prof.preferredSize) {
                            await t.updatePreferences(size: size);
                          }
                          await t.createCollection(
                            plan,
                            reason: _themes.isEmpty
                                ? null
                                : 'Themes you chose: '
                                      '${_themes.map(themeName).join(', ')}',
                          );
                          widget.onCreated();
                          t.nextInCycle();
                        },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Create collection and start cycle 1'),
                ),
              ),
            ),
          ] else if (plan is Shortage) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Not enough suitable puzzles',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: Space.xs),
                Text(plan.message, style: muted),
                const SizedBox(height: Space.sm),
                library,
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!_reuse && plan.availableWithReuse >= size)
                    OutlinedButton(
                      onPressed: () => setState(() => _reuse = true),
                      child: const Text(
                        'Allow puzzles from earlier collections',
                      ),
                    ),
                  if (size > 50)
                    OutlinedButton(
                      onPressed: () =>
                          setState(() => _size = size == 200 ? 100 : 50),
                      child: Text('Use ${size == 200 ? 100 : 50} puzzles'),
                    ),
                  FilledButton.icon(
                    onPressed: () => showPuzzleDownloads(context),
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('Download puzzles'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SidePair(config, summary, flexA: 60, flexB: 40),
        const SizedBox(height: Space.md),
        const _History(),
      ],
    );
  }
}

/// `38,770`.
String _thousands(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => ',');

/// What starting this collection means: how many puzzles of which kind, how
/// hard, and how long they take.
class _CycleSummary extends StatelessWidget {
  const _CycleSummary(this.plan, {required this.library});
  final CollectionPlan plan;
  final Widget library;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: PlyPalette.of(context).muted,
    );
    final n = plan.puzzles.length;
    final pace = woodpeckerPace(n);
    Widget row(String label, String value) => Column(
      children: [
        const Hairline(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(label, style: muted),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Cycle 1 summary', style: theme.textTheme.titleMedium),
        const SizedBox(height: Space.sm),
        Text('$n puzzles in all', style: theme.textTheme.titleLarge),
        const SizedBox(height: Space.sm),
        row('Mix', '${plan.general} general + ${plan.targeted} targeted'),
        row('Difficulty', _range(plan)),
        row('Session', _paceLine(n)),
        row('Cycle 1', 'about ${plural(pace.days, 'day')}'),
        const Hairline(),
        const SizedBox(height: Space.sm),
        library,
      ],
    );
  }
}

String _range(CollectionPlan plan) =>
    '${plan.center - plan.halfWidth}–${plan.center + plan.halfWidth}';

/// The ways to shape the next collection, in one row, then the themes the
/// player chose as removable chips. With none chosen, kiv picks a mix.
class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.chosen,
    required this.onAdd,
    required this.onRemove,
    required this.onCustom,
  });
  final Set<String> chosen;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: onCustom,
          icon: const Icon(Icons.tune, size: 18),
          label: const Text('Custom collection'),
        ),
        OutlinedButton.icon(
          key: const Key('theme-add'),
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 18),
          label: Text(
            chosen.isEmpty ? 'Choose themes' : 'Add or change themes',
          ),
        ),
        for (final th in chosen)
          InputChip(
            label: Text(themeName(th)),
            visualDensity: VisualDensity.compact,
            onDeleted: () => onRemove(th),
            deleteIcon: const Icon(Icons.cancel, size: 18),
            deleteButtonTooltipMessage: 'Remove ${themeName(th)}',
          ),
      ],
    );
  }
}

class _PlanPreview extends StatelessWidget {
  const _PlanPreview(this.plan, {this.chosen = const {}});
  final CollectionPlan plan;

  /// Themes the player picked; empty means the recommended mix.
  final Set<String> chosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = <String, int>{};
    for (final p in plan.puzzles) {
      counts[p.primaryTheme] = (counts[p.primaryTheme] ?? 0) + 1;
    }
    final top = counts.entries.toList()
      ..sort((a, b) {
        final d = b.value.compareTo(a.value);
        return d != 0 ? d : themeName(a.key).compareTo(themeName(b.key));
      });
    // The themes this collection is aimed at stand out, and always show.
    final aimed = {...plan.targetThemes, ...chosen};
    final shown = [
      for (final (i, e) in top.indexed)
        if (i < 10 || aimed.contains(e.key)) e,
    ];
    final general = chartColor(context);
    final targeted = theme.colorScheme.primary;
    final tint = accentTint(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StatTiles([
          (
            label: 'Difficulty',
            value: _range(plan),
            dot: null,
            tooltip:
                'Lichess puzzle ratings, centred a little below your '
                'level so most puzzles are solvable.',
          ),
          (
            label: 'General',
            value: '${plan.general}',
            dot: general,
            tooltip: 'A broad mix at your level.',
          ),
          (
            label: 'Targeted',
            value: '${plan.targeted}',
            dot: targeted,
            tooltip: plan.targetThemes.isEmpty
                ? 'No clear weak themes yet; a broad mix instead.'
                : 'Aimed at: ${plan.targetThemes.map(themeName).join(', ')}',
          ),
        ]),
        const SizedBox(height: Space.sm),
        PlyShareBar(of: 'this collection', [
          (label: 'General', value: plan.general, color: general),
          (label: 'Targeted', value: plan.targeted, color: targeted),
        ]),
        const SizedBox(height: Space.md),
        if (plan.widened) ...[
          Text(
            'There are too few of these at your level, so the difficulty range '
            'is wider than usual.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
        ],
        Text(
          chosen.isNotEmpty
              ? 'Only puzzles with at least one of your themes:'
              : plan.targetThemes.isEmpty
              ? 'A broad mix of tactical themes:'
              : 'Extra practice on ${plan.targetThemes.map(themeName).join(', ')}; '
                    'themes in this collection:',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in shown)
              if (aimed.contains(e.key))
                Tooltip(
                  message: 'Extra practice',
                  child: Chip(
                    avatar: LegendDot(targeted),
                    label: Text('${themeName(e.key)} ${e.value}'),
                    labelStyle: theme.textTheme.labelLarge?.copyWith(
                      color: tint.ink,
                    ),
                    backgroundColor: tint.fill,
                    side: BorderSide(color: tint.edge.withValues(alpha: 0.6)),
                    visualDensity: VisualDensity.compact,
                  ),
                )
              else
                Chip(
                  label: Text('${themeName(e.key)} ${e.value}'),
                  labelStyle: theme.textTheme.labelLarge,
                  visualDensity: VisualDensity.compact,
                ),
          ],
        ),
        if (plan.reusesOldPuzzles)
          Text(
            'Includes some puzzles from earlier collections.',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}

typedef _Tile = ({String label, String value, Color? dot, String tooltip});

/// Figures in tiles of one width, side by side, or below each other when the
/// text is too large for that.
class _StatTiles extends StatelessWidget {
  const _StatTiles(this.tiles);
  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final text = Theme.of(context).textTheme;
    Widget tile(_Tile t) => Tooltip(
      message: t.tooltip,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(PlyCorners.of(context).tile),
          border: Border.all(color: p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (t.dot != null) ...[
                  LegendDot(t.dot!),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    t.label,
                    style: text.labelSmall?.copyWith(color: p.muted),
                  ),
                ),
              ],
            ),
            // As tall when a long value is shrunk, so the tiles stay level.
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(26),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(t.value, style: text.titleLarge),
              ),
            ),
          ],
        ),
      ),
    );
    if (crowded(context)) {
      return Column(
        spacing: Space.sm,
        children: [for (final t in tiles) tile(t)],
      );
    }
    Widget row(Iterable<_Tile> tiles) => Row(
      spacing: Space.sm,
      children: [for (final t in tiles) Expanded(child: tile(t))],
    );
    // Narrow: the range gets a line of its own.
    if (MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(480)) {
      return Column(
        spacing: Space.sm,
        children: [tile(tiles.first), row(tiles.skip(1))],
      );
    }
    return row(tiles);
  }
}

// --- dashboard ---------------------------------------------------------------

class _Dashboard extends StatelessWidget {
  const _Dashboard(this.c);
  final TrainingCollection c;

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final cycle = c.currentCycle!;
    final sum = AttemptSummary(cycle.attempts);

    final progress = _Card(
      child: Row(
        children: [
          PlyRadialGauge(
            value: cycle.done / c.size,
            color: chartColor(context),
            size: 112,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${cycle.done}', style: theme.textTheme.headlineSmall),
                Text('of ${c.size}', style: muted),
              ],
            ),
          ),
          const SizedBox(width: Space.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Collection ${c.number} · ${c.size} puzzles',
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'Cycle ${cycle.number} of ${c.plannedCycles} · '
                  '${cycle.remaining} to go',
                  style: muted,
                ),
                if (cycleTargetSummary(c, cycle) case final target?)
                  Text(target, style: muted),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Hotkeys(
                      bindings: () => onwardKeys(t.nextInCycle),
                      child: FilledButton.icon(
                        onPressed: t.nextInCycle,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(
                          cycle.done == 0
                              ? 'Start cycle ${cycle.number}'
                              : 'Continue training',
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _confirmAbandon(context, c),
                      child: const Text('Abandon collection'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    Widget rate(String label, double? value, String tooltip) => Tooltip(
      message: tooltip,
      child: Column(
        children: [
          PlyRadialGauge(
            value: (value ?? 0) / 100,
            color: classColor(context, MoveClass.best),
            size: 88,
            child: PlyFigure(
              value?.round().toString(),
              style: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(label, style: muted),
        ],
      ),
    );

    final rates = _Card(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          rate(
            'First try',
            sum.firstTryRate,
            'Solved with no wrong move and no hint, this cycle so far.',
          ),
          rate('Solved', sum.solvedRate, 'Solved at all, with or without help'),
        ],
      ),
    );

    final figures = _Card(
      // Halfway down beside the taller gauges.
      child: Center(
        heightFactor: 1,
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: Space.md,
            runSpacing: Space.lg,
            children: [
              _Figure('${_streak(c)}', 'First-try streak'),
              _Figure(_time(sum.averageTime), 'Average time'),
              _Figure('${_trainingDays(c)}', 'Training days'),
              _Figure(
                '${t.profile!.estimate.round()}',
                'Puzzle level',
                tooltip:
                    'Estimated Lichess puzzle rating '
                    '(confidence: ${confidenceLabel(t.profile!.deviation)}).',
              ),
              if (c.cycles.length > 1)
                _Figure(
                  '${masteredCount(c)}',
                  'Mastered',
                  tooltip: const MasteryRulesNote().text,
                ),
            ],
          ),
        ),
      ),
    );

    Widget legend(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LegendDot(color),
        const SizedBox(width: Space.xs),
        Text(label, style: muted),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        progress,
        LayoutBuilder(
          builder: (context, box) => box.maxWidth < 640
              ? Column(children: [rates, figures])
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: rates),
                      const SizedBox(width: Space.md),
                      Expanded(child: figures),
                    ],
                  ),
                ),
        ),
        _Card(child: _CyclePath(c)),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Space.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Cycle ${cycle.number} puzzles',
                    style: theme.textTheme.titleSmall,
                  ),
                  legend(PlyPalette.of(context).green, 'First try'),
                  legend(
                    classColor(context, MoveClass.inaccuracy),
                    'With help',
                  ),
                  legend(classColor(context, MoveClass.blunder), 'Missed'),
                  legend(classColor(context, MoveClass.forced), 'Skipped'),
                ],
              ),
              const SizedBox(height: Space.md),
              _CycleMap(cycle),
            ],
          ),
        ),
        const _History(),
      ],
    );
  }
}

/// A figure with its name below it.
class _Figure extends StatelessWidget {
  const _Figure(this.value, this.label, {this.tooltip});
  final String value;
  final String label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final figure = SizedBox(
      width: 92,
      child: Column(
        children: [
          Text(value, style: theme.textTheme.titleLarge),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
    return tooltip == null ? figure : Tooltip(message: tooltip!, child: figure);
  }
}

/// Text for the provisional-mastery tooltip.
class MasteryRulesNote {
  const MasteryRulesNote([this.rules = const MasteryRules()]);
  final MasteryRules rules;
  String get text =>
      'Solved first try, without hints, within ${rules.maxSeconds} s in the '
      'last ${rules.cycles} cycles. A rough guide, not a measure of skill.';
}

Future<void> _confirmAbandon(BuildContext context, TrainingCollection c) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Abandon this collection?'),
      content: const Text(
        'Its results stay in your history, but you cannot continue it. '
        'kiv then plans a new collection.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep training'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Abandon'),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await _watch(context).abandonActive();
  }
}

/// Every collection so far, newest first; tap one for its results.
class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final list = t.store.collections.reversed.toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Collection history', style: theme.textTheme.titleSmall),
          for (final c in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: PlyRadialGauge(
                value:
                    (c.cycles.isEmpty
                        ? 0
                        : AttemptSummary(c.cycles.last.attempts).firstTryRate ??
                              0) /
                    100,
                color: classColor(context, MoveClass.best),
                size: 36,
              ),
              title: Text(
                'Collection ${c.number} · ${c.size} puzzles · '
                '${switch (c.status) {
                  CollectionStatus.active => 'in progress',
                  CollectionStatus.completed => 'completed',
                  CollectionStatus.abandoned => 'abandoned',
                }}',
              ),
              subtitle: Text(
                c.cycles.isEmpty
                    ? 'Not started'
                    : 'First-try accuracy by cycle: ${c.cycles.map((cy) => _pct(AttemptSummary(cy.attempts).firstTryRate)).join(' → ')}',
                style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: _CollectionReport(c),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
