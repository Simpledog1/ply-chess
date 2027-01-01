part of 'training_screen.dart';

/// The puzzle being solved: a large board and a focused side panel.
class _SolveView extends StatelessWidget {
  const _SolveView();

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    // Demos jump to their last frame when the system asks for calm.
    _watch(context).reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final panel = Container(
              width: wide ? 400 : null,
              decoration: p.panelBox(),
              clipBehavior: Clip.antiAlias,
              child: const _SolvePanel(),
            );
            if (wide) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(child: Center(child: _PuzzleBoard())),
                    const SizedBox(width: 16),
                    panel,
                  ],
                ),
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: SizedBox(
                    height: c.maxHeight * 0.55,
                    child: const Center(child: _PuzzleBoard()),
                  ),
                ),
                Expanded(child: panel),
              ],
            );
          },
        ),
      ),
    );
  }
}

(Square, Square)? _squares(String? uci) => uci == null
    ? null
    : (
        Square.fromName(uci.substring(0, 2)),
        Square.fromName(uci.substring(2, 4)),
      );

/// The puzzle board. It shows what the session wants seen: a wrong move
/// in red (then taken back, or punished on the board), a right move in
/// green, the solution step by step. Moves are only accepted when no
/// feedback is playing.
class _PuzzleBoard extends StatelessWidget {
  const _PuzzleBoard();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final s = t.session!;
    final sol = s.solver;
    final hint = s.hint;
    final fb = s.feedback;
    final last = s.boardMove;
    // The move just made by the player (not the opponent's reply).
    final playerMove =
        last != null &&
        (s.shownMove != null ||
            fb == MoveFeedback.correct ||
            fb == MoveFeedback.solved);
    final wrongShown = fb == MoveFeedback.wrong && s.shownMove != null;
    final good = fb == MoveFeedback.correct || fb == MoveFeedback.solved;
    return FeedbackBoard(
      position: s.boardPosition,
      orientation: sol.solver,
      feedback: wrongShown || good ? fb : MoveFeedback.none,
      feedbackId: s.feedbackId,
      lastMove: _squares(last),
      markMove: wrongShown || (good && playerMove) ? _squares(last) : null,
      hintFrom: hint?.from != null && hint?.move == null ? hint!.from : null,
      arrow: _squares(s.solutionArrow ?? hint?.move),
      arrowColor: s.solutionArrow != null
          ? feedbackGreen.withValues(alpha: 0.85)
          : null,
      gameMove: s.showGameMove && !s.over && !s.busy && s.peek == 0
          ? _squares(s.game?.playedUci)
          : null,
      onMove: s.over || s.busy || s.peek > 0 || sol.replyPending
          ? null
          : t.play,
      demo: s.demo,
      onDemoCancel: t.rewind,
    );
  }
}

/// While a wrong move is being demonstrated (or looked up): what it is, why
/// the move fails, and the ways out. Nothing here blocks the player: a click
/// on the board, Esc or Space also go back.
class _DemoBar extends StatelessWidget {
  const _DemoBar(this.s);
  final PuzzleSession s;

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final d = s.demo?.demo;
    final good = d?.good ?? false;
    final color = good ? p.green : p.red;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: p.cardBox(accent: color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.searching
                ? 'Checking why…'
                : good
                ? 'The better move'
                : 'Refutation',
            style: theme.textTheme.labelLarge?.copyWith(color: color),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Hotkeys(
                bindings: () => {...onwardKeys(t.rewind), retryKey: t.rewind},
                child: FilledButton(
                  onPressed: t.rewind,
                  child: Text(
                    !s.over
                        ? 'Try again'
                        : s.gameDemo
                        ? 'Back to the position'
                        : 'See the solution',
                  ),
                ),
              ),
              if (d != null)
                OutlinedButton(
                  onPressed: t.replayDemo,
                  child: const Text('Replay'),
                ),
              if (d != null && !good && !s.over)
                OutlinedButton(
                  onPressed: t.showBestDemo,
                  child: const Text('Show best move'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Click the board, or press Esc or Space, to go back.',
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _SolvePanel extends StatelessWidget {
  const _SolvePanel();

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final s = t.session!;
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final calibration = s.kind == SessionKind.calibration;
    final own = s.kind == SessionKind.blunder;
    final quick = s.kind == SessionKind.quickFix;
    final leech = s.kind == SessionKind.leech;
    final c = t.active;
    final side = s.solver.solver == Side.white ? 'White' : 'Black';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, Space.sm, 6, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  own
                      ? 'Your blunders'
                      : s.kind == SessionKind.quickFix
                      ? 'Quick fix'
                      : leech
                      ? 'Leech drill'
                      : calibration
                      ? 'Calibration'
                      : 'Puzzle Training',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: PlyPalette.of(context).muted,
                  ),
                ),
              ),
              const _PuzzleSoundToggle(),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Text(
                quick
                    ? 'Quick fix · Puzzle ${s.number} of ${s.total}'
                    : leech
                    ? 'Cleared ${s.number - 1} of ${s.total}'
                    : calibration || own
                    ? 'Puzzle ${s.number} of ${s.total}'
                    : 'Collection ${c?.number} · Cycle '
                          '${c?.currentCycle?.number ?? c?.cycles.length} of '
                          '${c?.plannedCycles} · Puzzle ${s.number} of ${s.total}',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              // A quick fix or leech drill leaves no trace in a collection.
              if (!own && !quick && !leech)
                _ResultStrip(
                  attempts: calibration
                      ? t.profile!.calibration
                      : c?.currentCycle?.attempts ??
                            c?.cycles.lastOrNull?.attempts ??
                            const [],
                  number: s.number,
                  total: s.total,
                ),
              const SizedBox(height: 12),
              if (s.game case final game?) ...[
                GameContextCard(
                  game,
                  over: s.over,
                  showMove: s.showGameMove,
                  onShowMove: (_) => t.toggleGameMove(),
                  peek: s.peek,
                  onPeek: s.busy ? null : t.peek,
                  onWhy: s.busy ? null : () => unawaited(t.whyGameMove()),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 14,
                    color: side == 'White' ? Colors.white : Colors.black,
                    shadows: const [Shadow(blurRadius: 2)],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tooltip(
                      message:
                          'Checked against the full Lichess solution; any '
                          'checkmate also counts',
                      child: Text(
                        s.over
                            ? 'You played $side'
                            : '$side to move: find the best move',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                runSpacing: 8,
                children: [
                  const _Clock(),
                  if (!own) _Stat('Puzzle rating', '${s.puzzle.rating}'),
                  if (s.puzzle.playerMoves > 1)
                    _Stat('Moves to find', '${s.puzzle.playerMoves}'),
                ],
              ),
              const SizedBox(height: 12),
              // Fades in each new message, so every move visibly registers.
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: s.message == null
                    ? const SizedBox.shrink()
                    : KeyedSubtree(
                        key: ValueKey('${s.feedbackId} ${s.message}'),
                        child: _Feedback(s),
                      ),
              ),
              const SizedBox(height: 12),
              if (s.searching || s.demo != null) ...[
                _DemoBar(s),
                const SizedBox(height: 12),
              ] else if (t.refute != null &&
                  s.lastWrong != null &&
                  s.feedback == MoveFeedback.wrong &&
                  !s.over &&
                  !s.busy) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: t.why,
                    icon: const Icon(Icons.help_outline, size: 18),
                    label: const Text('Why?'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!s.over)
                Hotkeys(
                  bindings: () => {
                    retryKey: s.busy ? null : t.resetPuzzle,
                    hintKey:
                        s.busy ||
                            s.solver.replyPending ||
                            !(t.profile?.hintsEnabled ?? true)
                        ? null
                        : t.hint,
                  },
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (t.profile?.hintsEnabled ?? true)
                        Tooltip(
                          message:
                              'First the theme, then the piece, then the '
                              'move. Costs first-try credit.',
                          child: OutlinedButton.icon(
                            onPressed: s.busy || s.solver.replyPending
                                ? null
                                : t.hint,
                            icon: const Icon(Icons.lightbulb_outline, size: 18),
                            label: Text(
                              s.solver.hintLevel == 0
                                  ? 'Hint'
                                  : 'More (${s.solver.hintLevel}/3)',
                            ),
                          ),
                        ),
                      Tooltip(
                        message: 'Back to the starting position',
                        child: OutlinedButton.icon(
                          onPressed: s.busy ? null : t.resetPuzzle,
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: const Text('Reset'),
                        ),
                      ),
                      Tooltip(
                        message:
                            'The solution is played for you; the puzzle counts '
                            'as not solved',
                        child: OutlinedButton.icon(
                          onPressed: s.busy ? null : t.showSolution,
                          icon: const Icon(Icons.flag_outlined, size: 18),
                          label: const Text('Give up'),
                        ),
                      ),
                      Tooltip(
                        message: 'Skip this puzzle (recorded as skipped)',
                        child: TextButton(
                          onPressed: s.busy ? null : t.skip,
                          child: const Text('Skip'),
                        ),
                      ),
                      if (own)
                        Tooltip(
                          message: 'Never ask this position again, here or in habit drills',
                          child: TextButton(
                            onPressed: s.busy
                                ? null
                                : () => snackKnown(context, t.knowBlunder()),
                            child: const Text('I know this'),
                          ),
                        ),
                    ],
                  ),
                )
              else
                _Result(s),
            ],
          ),
        ),
        Divider(height: 1, color: p.line),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Tooltip(
            message: s.over ? '' : 'This puzzle starts again later',
            child: TextButton.icon(
              onPressed: t.closeSession,
              icon: Icon(s.over ? Icons.arrow_back : Icons.pause, size: 18),
              label: Text(s.over ? 'Back to the overview' : 'Pause'),
            ),
          ),
        ),
      ],
    );
  }
}

/// Switches the right, wrong, hint and solved sounds on and off. It is the
/// "Puzzle feedback" switch of Settings; piece sounds are left alone.
class _PuzzleSoundToggle extends StatelessWidget {
  const _PuzzleSoundToggle();

  @override
  Widget build(BuildContext context) {
    final settings = Services.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final muted = settings.mutedSounds.contains(SoundCategory.puzzles);
        return IconButton(
          tooltip: muted ? 'Unmute puzzle sounds' : 'Mute puzzle sounds',
          onPressed: () => settings.update((x) {
            muted
                ? x.mutedSounds.remove(SoundCategory.puzzles)
                : x.mutedSounds.add(SoundCategory.puzzles);
          }),
          icon: Icon(
            muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            size: 18,
          ),
        );
      },
    );
  }
}

/// Elapsed time on the current puzzle.
class _Clock extends StatefulWidget {
  const _Clock();

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _watch(context).session;
    return _Stat('Time', _time(s?.clock.elapsed));
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback(this.s);
  final PuzzleSession s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final good =
        s.feedback == MoveFeedback.correct || s.feedback == MoveFeedback.solved;
    final bad = s.feedback == MoveFeedback.wrong;
    final color = good
        ? PlyPalette.of(context).green
        : bad
        ? PlyPalette.of(context).red
        : PlyPalette.of(context).muted;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: PlyPalette.of(context).cardBox(accent: color),
      child: Row(
        children: [
          Icon(
            size: good || bad ? 22 : 18,
            good
                ? Icons.check_circle
                : bad
                ? Icons.cancel
                : Icons.info_outline,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.message!,
              style: good || bad
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// After the puzzle: outcome, the idea, the solution, time and help used.
class _Result extends StatelessWidget {
  const _Result(this.s);
  final PuzzleSession s;

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final a = s.result!;
    final title = a.firstTryCorrect
        ? 'Solved first try'
        : a.solved
        ? 'Solved with help'
        : a.skipped
        ? 'Skipped'
        : 'Not solved';
    final motifs = s.puzzle.motifs;
    final own = s.kind == SessionKind.blunder;
    final quick = s.kind == SessionKind.quickFix;
    final leech = s.kind == SessionKind.leech;
    final next = leech
        ? (t.leechRemaining > 0 ? 'Next puzzle' : 'Done')
        : own || quick
        ? (s.number < s.total ? 'Next puzzle' : 'Done')
        : s.kind == SessionKind.calibration
        ? (t.profile!.calibration.length >= t.config.calibrationLength
              ? 'Finish calibration'
              : 'Next puzzle')
        : ((t.active?.currentCycle?.remaining ?? 0) == 0
              ? 'See the cycle results'
              : 'Next puzzle');
    void onward() {
      final more = own
          ? t.nextBlunder()
          : quick
          ? t.nextQuickFix()
          : leech
          ? t.nextLeech()
          : s.kind == SessionKind.calibration
          ? t.nextCalibration()
          : t.nextInCycle();
      if (!more) t.closeSession();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: p.cardBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            own
                ? 'In the game you played '
                      '${t.blunders?.byId(s.puzzle.id)?.played ?? 'another move'}.'
                : motifs.isEmpty
                ? 'Idea: ${s.puzzle.themes.contains('mate') ? 'a forced checkmate' : 'the most forcing continuation'}.'
                : 'Idea: ${motifs.map(themeName).join(', ')}.',
            style: theme.textTheme.bodyMedium,
          ),
          Text(
            'Solution: ${formatSolution(s.puzzle)}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            [
              'Time ${_time(Duration(milliseconds: a.elapsedMs))}',
              '${a.wrongMoves} wrong move${a.wrongMoves == 1 ? '' : 's'}',
              a.hintLevel == 0 ? 'no hints' : 'hint level ${a.hintLevel}',
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: () => _analyse(context, s.puzzle),
              icon: const Icon(Icons.manage_search, size: 18),
              label: const Text('Analyse this puzzle'),
            ),
          ),
          if (own)
            Tooltip(
              message: 'Never ask this position again, here or in habit drills',
              child: TextButton(
                onPressed: s.busy
                    ? null
                    : () => snackKnown(context, t.knowBlunder()),
                child: const Text('I know this'),
              ),
            ),
          Hotkeys(
            // While a line plays, the keys go back to the position first.
            bindings: () =>
                onwardKeys(s.busy || s.demo != null ? null : onward),
            child: FilledButton.icon(
              autofocus: true,
              onPressed: onward,
              icon: const Icon(Icons.arrow_forward),
              label: Text(next),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the puzzle on an analysis board of its own, with the engine on.
/// The finished puzzle stays in Training for when the player comes back, and
/// Analyze keeps whatever it was showing.
void _analyse(BuildContext context, Puzzle puzzle) {
  final services = Services.of(context);
  var g = ChessGame.fromFen(puzzle.fen);
  for (final uci in puzzle.moves) {
    g = g.playUci(g.length, uci) ?? g;
  }
  // Start where the puzzle started, seen from the solver's side.
  services.analysePuzzle(g, orientation: puzzle.solver);
}
