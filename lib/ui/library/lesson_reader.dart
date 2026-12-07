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

  @override
  void initState() {
    super.initState();
    _open(0);
  }

  @override
  void dispose() {
    _reply?.cancel();
    super.dispose();
  }

  void _open(int i) {
    _reply?.cancel();
    _index = i;
    _solver = widget.examples.isEmpty ? null : PuzzleSolver(widget.examples[i]);
    _message = null;
  }

  void _play(NormalMove move) {
    final s = _solver!;
    final sound = Services.of(context).sound;
    final verdict = s.play(move);
    switch (verdict) {
      case MoveVerdict.correct:
        unawaited(sound?.play(Sfx.correct));
        _message = 'Correct! Keep going.';
        _reply = Timer(const Duration(milliseconds: 450), () {
          final before = s.position;
          final next = Move.parse(s.puzzle.moves[s.index])!;
          setState(s.reply);
          unawaited(sound?.play(moveSound(before, next)));
        });
      case MoveVerdict.solved:
        unawaited(sound?.play(Sfx.solved));
        _message = 'Solved!';
        final settings = Services.of(context).settings;
        unawaited(settings.update((x) => x.libraryDone.add(s.puzzle.id)));
      case MoveVerdict.wrong:
        unawaited(sound?.play(Sfx.wrong));
        _message = 'Not this move. Try again.';
      case MoveVerdict.revealed || MoveVerdict.ignored:
        break;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final l = widget.lesson;
    final s = _solver;
    final done = Services.of(context).settings.libraryDone;
    final side = s?.solver == Side.white ? 'White' : 'Black';
    return _ReaderLayout(
      board: s == null
          ? const ChessBoard(position: Chess.initial, orientation: Side.white)
          : ChessBoard(
              position: s.position,
              orientation: s.solver,
              lastMove: _squares(s.lastMove),
              onMove: s.finished || s.replyPending ? null : _play,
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
                  accent: s.solved ? const Color(0xFF7FB13D) : null,
                ),
                child: Text(_message!, style: theme.textTheme.titleSmall),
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
