part of 'library_screen.dart';

/// One lesson: the text beside an interactive practice position.
class _LessonReader extends StatefulWidget {
  const _LessonReader({
    super.key,
    required this.lesson,
    required this.examples,
    required this.onClose,
  });
  final LibraryLesson lesson;
  final List<Puzzle> examples;
  final VoidCallback onClose;

  @override
  State<_LessonReader> createState() => _LessonReaderState();
}

class _LessonReaderState extends State<_LessonReader> {
  int _index = 0;
  PuzzleSolver? _solver;
  String? _message;
  Timer? _reply;

  // How the last move went, and the demo of why a wrong one fails.
  MoveFeedback _fb = MoveFeedback.none;
  int _fbId = 0;
  (Square, Square)? _mark;
  Position? _shown;
  (Position, Move)? _wrong;
  DemoPlayer? _demo;
  bool _searching = false;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _open(0);
  }

  @override
  void dispose() {
    _reply?.cancel();
    _demo?.cancel();
    super.dispose();
  }

  /// Puts the board back on the player's turn.
  void _takeBack() {
    _demo?.cancel();
    _demo = null;
    _searching = false;
    _token++;
    _shown = null;
    _mark = null;
    _fb = MoveFeedback.none;
  }

  /// Plays out how the last wrong move is punished, if the engine can say.
  void _why() {
    final (before, move) = _wrong!;
    final services = Services.of(context);
    final token = ++_token;
    setState(() => _searching = true);
    final expected = Move.parse(_solver!.puzzle.moves[_solver!.index]);
    unawaited(
      findRefutation(
        before: before,
        played: move,
        fetch: services.refuter,
        cancel: services.engine.stop,
        escapeTarget:
            expected is NormalMove && before.board.pieceAt(expected.to) != null
            ? expected.to
            : null,
      ).then((d) {
        if (!mounted || token != _token) return;
        if (d == null) {
          setState(() => _searching = false);
          _reply = Timer(
            paced(const Duration(milliseconds: 700)),
            () => mounted ? setState(_takeBack) : null,
          );
          return;
        }
        setState(() {
          _searching = false;
          _message = d.why.text;
          _demo = DemoPlayer(
            d,
            sound: (x) => unawaited(services.sound?.play(x)),
            instant: MediaQuery.disableAnimationsOf(context),
          )..play();
        });
      }),
    );
  }

  void _open(int i) {
    _reply?.cancel();
    _takeBack();
    _wrong = null;
    _index = i;
    _solver = widget.examples.isEmpty ? null : PuzzleSolver(widget.examples[i]);
    _message = null;
  }

  void _play(NormalMove move) {
    final s = _solver!;
    final sound = Services.of(context).sound;
    final before = s.position;
    final verdict = s.play(move);
    _fbId++;
    _mark = (move.from, move.to);
    switch (verdict) {
      case MoveVerdict.correct:
        unawaited(sound?.play(Sfx.correct, after: pieceSound(before, move)));
        _fb = MoveFeedback.correct;
        _message = 'Correct! Keep going.';
        _reply = Timer(paced(const Duration(milliseconds: 450)), () {
          final before = s.position;
          final next = Move.parse(s.puzzle.moves[s.index])!;
          setState(() {
            s.reply();
            _fb = MoveFeedback.none;
            _mark = null;
          });
          unawaited(sound?.play(moveSound(before, next)));
        });
      case MoveVerdict.solved:
        unawaited(sound?.play(Sfx.solved, after: pieceSound(before, move)));
        _fb = MoveFeedback.solved;
        _message = 'Solved!';
        unawaited(Services.of(context).learning.markSolved(s.puzzle.id));
      case MoveVerdict.wrong:
        unawaited(sound?.play(Sfx.wrong, after: pieceSound(before, move)));
        _fb = MoveFeedback.wrong;
        _shown = before.play(move);
        _wrong = (before, move);
        _message = 'Not this move. Try again.';
        if (Services.of(context).settings.demonstrateWrong) {
          _why();
        } else {
          _reply = Timer(
            paced(const Duration(milliseconds: 900)),
            () => mounted ? setState(_takeBack) : null,
          );
        }
      case MoveVerdict.revealed || MoveVerdict.ignored:
        _mark = null;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final l = widget.lesson;
    final s = _solver;
    final done = Services.of(context).learning.solvedIds;
    final side = s?.solver == Side.white ? 'White' : 'Black';
    return _ReaderLayout(
      board: s == null
          ? const ChessBoard(position: Chess.initial, orientation: Side.white)
          : FeedbackBoard(
              position: _shown ?? s.position,
              orientation: s.solver,
              feedback: _fb,
              feedbackId: _fbId,
              lastMove: _squares(s.lastMove),
              markMove: _mark,
              onMove: s.finished || s.replyPending || _shown != null
                  ? null
                  : _play,
              demo: _demo,
              onDemoCancel: () => setState(_takeBack),
            ),
      page: _LessonPage(
        reading: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onClose,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('All lessons'),
            ),
          ),
          Text(
            l.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${l.level} · ${l.summary}',
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          for (final (heading, text) in l.sections) ...[
            const SizedBox(height: 16),
            Text(heading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(text, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
          ],
        ],
        practice: [
          Text('Your turn', style: theme.textTheme.titleMedium),
          if (s == null)
            const Text('No practice positions are available.')
          else ...[
            Text(
              '$side to move. Play the best move on the board.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < widget.examples.length; i++)
                  ChoiceChip(
                    label: Text('Position ${i + 1}'),
                    avatar: done.contains(widget.examples[i].id)
                        ? const Icon(Icons.check_circle, size: 16)
                        : null,
                    showCheckmark: false,
                    selected: i == _index,
                    onSelected: (_) => setState(() => _open(i)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_message != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: p.cardBox(
                  accent: s.solved ? const Color(0xFF7FA650) : null,
                ),
                child: Text(_message!, style: theme.textTheme.titleSmall),
              ),
            if (_searching || _demo != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: p.cardBox(accent: feedbackRed),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _searching ? 'Checking why…' : 'Refutation',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: feedbackRed,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () => setState(_takeBack),
                          child: const Text('Try again'),
                        ),
                        if (_demo != null)
                          OutlinedButton(
                            onPressed: _demo!.play,
                            child: const Text('Replay'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Click the board, or press Esc or Space, to go back.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_wrong != null &&
                _fb == MoveFeedback.none &&
                !s.finished &&
                !Services.of(context).settings.demonstrateWrong)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _shown = _wrong!.$1.play(_wrong!.$2);
                      _mark = (
                        (_wrong!.$2 as NormalMove).from,
                        (_wrong!.$2 as NormalMove).to,
                      );
                      _fb = MoveFeedback.wrong;
                      _why();
                    }),
                    icon: const Icon(Icons.help_outline, size: 18),
                    label: const Text('Why?'),
                  ),
                ),
              ),
            if (s.solved) ...[
              const SizedBox(height: 6),
              Text('Solution: ${formatSolution(s.puzzle)}'),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: s.finished
                      ? null
                      : () => setState(() {
                          _reply?.cancel();
                          s.showSolution();
                          _message = 'Solution: ${formatSolution(s.puzzle)}';
                        }),
                  child: const Text('Show solution'),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _open(_index)),
                  child: const Text('Start over'),
                ),
                if (_index + 1 < widget.examples.length)
                  FilledButton(
                    onPressed: () => setState(() => _open(_index + 1)),
                    child: const Text('Next position'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Solve about 50 puzzles with this idea three times, at your level.',
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('lesson-train'),
              onPressed: () => trainThemes(
                context,
                (estimate) => criteriaForThemes({l.theme}, estimate),
                button: 'Train this idea',
              ),
              icon: const Icon(Icons.fitness_center, size: 18),
              label: const Text('Train this idea'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The text scrolls; the practice area stays in view below it, so the
/// verdict on a move is never off screen.
class _LessonPage extends StatelessWidget {
  const _LessonPage({required this.reading, required this.practice});
  final List<Widget> reading;
  final List<Widget> practice;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(18), children: reading),
        ),
        const Divider(height: 1),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: c.maxHeight * 0.6),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: practice,
            ),
          ),
        ),
      ],
    ),
  );
}
