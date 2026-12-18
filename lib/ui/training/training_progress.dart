part of 'training_screen.dart';

/// How a finished puzzle went, as a colour, icon and word.
(Color, IconData, String) _outcome(Attempt a) => a.firstTryCorrect
    ? (classColorGood, Icons.check, 'solved first try')
    : a.solved
    ? (const Color(0xFFD9AE3A), Icons.check, 'solved with help')
    : a.skipped
    ? (const Color(0xFF888D93), Icons.skip_next, 'skipped')
    : (const Color(0xFFD0514B), Icons.close, 'not solved');

/// One square of a cycle's results; empty for puzzles still to come.
class _ResultSquare extends StatelessWidget {
  const _ResultSquare({
    required this.number,
    this.attempt,
    this.current = false,
    this.size = 22,
  });

  final int number;
  final Attempt? attempt;
  final bool current;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final o = attempt == null ? null : _outcome(attempt!);
    final label =
        'Puzzle $number: ${o?.$3 ?? (current ? 'current' : 'to come')}';
    return Tooltip(
      message: label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: o == null ? p.background : badgeColors(context, o.$1).$1,
          borderRadius: BorderRadius.circular(controlRadius),
          border: Border.all(
            color: current ? Theme.of(context).colorScheme.primary : p.line,
            width: current ? 2 : 1,
          ),
        ),
        child: o == null
            ? null
            : Icon(
                o.$2,
                size: size * 0.68,
                color: badgeColors(context, o.$1).$2,
              ),
      ),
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
    Widget stage(int n) {
      final cy = c.cycle(n);
      final done = cy?.status == CycleStatus.completed;
      final current = cy != null && !done;
      final sum = cy == null ? null : AttemptSummary(cy.attempts);
      final color = done
          ? classColorGood
          : current
          ? theme.colorScheme.primary
          : null;
      final started = sum != null && sum.attempted > 0;
      return Expanded(
        child: Container(
          margin: EdgeInsets.only(left: n == 1 ? 0 : Space.sm),
          padding: const EdgeInsets.all(Space.md),
          decoration: p.cardBox(accent: color),
          child: Row(
            children: [
              Ring(
                parts: [if (started) (sum.firstTryRate ?? 0, classColorGood)],
                total: 100,
                size: 44,
                center: Icon(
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
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (var n = 1; n <= c.plannedCycles; n++) stage(n)],
    );
  }
}

/// Every puzzle of the current cycle at a glance.
class _CycleMap extends StatelessWidget {
  const _CycleMap(this.cycle);
  final TrainingCycle cycle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (var i = 0; i < cycle.order.length; i++)
        _ResultSquare(
          number: i + 1,
          attempt: i < cycle.attempts.length ? cycle.attempts[i] : null,
          current: i == cycle.attempts.length,
          size: 18,
        ),
    ],
  );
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
