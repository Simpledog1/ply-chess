part of 'training_screen.dart';

/// How a finished puzzle went, as a colour, icon and words.
(Color, IconData, String) _outcome(BuildContext context, Attempt a) =>
    a.firstTryCorrect
    ? (PlyPalette.of(context).green, Icons.check, 'solved first try')
    : a.solved
    ? (PlyPalette.of(context).yellow, Icons.check, 'solved with help')
    : a.skipped
    ? (classColor(context, MoveClass.forced), Icons.skip_next, 'skipped')
    : (PlyPalette.of(context).red, Icons.close, 'not solved');

/// One square of a cycle's results; empty for puzzles still to come.
class _ResultSquare extends StatelessWidget {
  const _ResultSquare({
    required this.number,
    this.attempt,
    this.current = false,
  });

  final int number;
  final Attempt? attempt;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final o = attempt == null ? null : _outcome(context, attempt!);
    return ResultSquare(
      tooltip: 'Puzzle $number: ${o?.$3 ?? (current ? 'current' : 'to come')}',
      outcome: o == null ? null : (o.$1, o.$2),
      current: current,
    );
  }
}

/// The last few results and the current puzzle, shown while solving.
class _ResultStrip extends StatelessWidget {
  const _ResultStrip({
    required this.attempts,
    required this.number,
    required this.total,
  });

  final List<Attempt> attempts;

  /// 1-based number of the puzzle on the board.
  final int number;
  final int total;

  static const _shown = 12;

  @override
  Widget build(BuildContext context) {
    // Keep the current puzzle near the right end of the strip.
    final first = math.max(
      1,
      math.min(number - _shown + 3, total - _shown + 1),
    );
    final last = math.min(total, first + _shown - 1);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var n = first; n <= last; n++)
          _ResultSquare(
            number: n,
            attempt: n <= attempts.length ? attempts[n - 1] : null,
            current: n == number,
          ),
      ],
    );
  }
}

/// The three cycles as a path: what each one scored and where you are.
class _CyclePath extends StatelessWidget {
  const _CyclePath(this.c);
  final TrainingCollection c;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final below = crowded(context);
    Widget stage(int n) {
      final cy = c.cycle(n);
      final done = cy?.status == CycleStatus.completed;
      final current = cy != null && !done;
      final sum = cy == null ? null : AttemptSummary(cy.attempts);
      final color = done
          ? PlyPalette.of(context).green
          : current
          ? theme.colorScheme.primary
          : null;
      final started = sum != null && sum.attempted > 0;
      return Container(
        margin: n == 1
            ? EdgeInsets.zero
            : below
            ? const EdgeInsets.only(top: Space.sm)
            : const EdgeInsets.only(left: Space.sm),
        padding: const EdgeInsets.all(Space.md),
        decoration: p.cardBox(accent: color),
        child: Row(
          children: [
            PlyRadialGauge(
              value: started ? (sum.firstTryRate ?? 0) / 100 : 0,
              color: PlyPalette.of(context).green,
              size: 44,
              child: Icon(
                done
                    ? Icons.check
                    : current
                    ? Icons.play_arrow
                    : Icons.lock_outline,
                size: 18,
                color: color ?? p.muted,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cycle $n', style: theme.textTheme.titleSmall),
                  Text(
                    started
                        ? '${_pct(sum.firstTryRate)} first try'
                        : current
                        ? 'Not started'
                        : 'Opens after cycle ${n - 1}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (started)
                    Text(
                      '${_time(sum.averageTime)} average',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (below) {
      return Column(
        children: [for (var n = 1; n <= c.plannedCycles; n++) stage(n)],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var n = 1; n <= c.plannedCycles; n++) Expanded(child: stage(n)),
        ],
      ),
    );
  }
}

/// Every puzzle of the current cycle at a glance.
class _CycleMap extends StatelessWidget {
  const _CycleMap(this.cycle);
  final TrainingCycle cycle;

  @override
  Widget build(BuildContext context) => PlyPuzzleMatrix(
    current: cycle.attempts.length,
    tiles: [
      for (var i = 0; i < cycle.order.length; i++)
        if (i < cycle.attempts.length)
          _tile(context, i + 1, cycle.attempts[i])
        else
          (
            tooltip:
                'Puzzle ${i + 1}: '
                '${i == cycle.attempts.length ? 'current' : 'to come'}',
            outcome: null,
          ),
    ],
  );

  static PlyPuzzleTile _tile(BuildContext context, int number, Attempt a) {
    final (color, icon, words) = _outcome(context, a);
    final time = _time(Duration(milliseconds: a.elapsedMs));
    return (
      tooltip: 'Puzzle $number: $words · $time',
      // The usual result stays plain, so the others stand out by shape too.
      outcome: (color, a.firstTryCorrect ? null : icon),
    );
  }
}

/// First-try solves in a row up to now, across the collection.
int _streak(TrainingCollection c) {
  var n = 0;
  for (final cy in c.cycles.reversed) {
    for (final a in cy.attempts.reversed) {
      if (!a.firstTryCorrect) return n;
      n++;
    }
  }
  return n;
}

/// Calendar days with at least one puzzle of this collection.
int _trainingDays(TrainingCollection c) => {
  for (final cy in c.cycles)
    for (final a in cy.attempts)
      (a.completedAt.year, a.completedAt.month, a.completedAt.day),
}.length;
