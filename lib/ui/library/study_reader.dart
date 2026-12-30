part of 'library_screen.dart';

/// Reads an annotated study move by move, with the author's comments.
class _StudyReader extends StatefulWidget {
  const _StudyReader({required this.studies, required this.onClose});
  final List<Study> studies;
  final VoidCallback onClose;

  @override
  State<_StudyReader> createState() => _StudyReaderState();
}

class _StudyReaderState extends State<_StudyReader> {
  int _chapter = 0;
  int _step = 0;

  void _go(int step) {
    final steps = widget.studies[_chapter].steps;
    final next = step.clamp(0, steps.length - 1);
    // One step forward plays its sound, like turning to the next move.
    if (next == _step + 1) {
      final move = Move.parse(steps[next].uci!)!;
      unawaited(
        Services.of(context).sound
            ?.play(moveSound(steps[next - 1].position, move)),
      );
    }
    setState(() => _step = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final study = widget.studies[_chapter];
    final step = study.steps[_step];
    final start = study.steps.first.position;
    String label(int i) {
      final before = study.steps[i - 1].position;
      final number = before.turn == Side.white
          ? '${before.fullmoves}. '
          : (i == 1 ? '${before.fullmoves}… ' : '');
      return '$number${study.steps[i].san}';
    }

    return _ReaderLayout(
      board: ChessBoard(
        position: step.position,
        orientation: start.turn,
        lastMove: _squares(step.uci),
      ),
      page: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Close study'),
                  ),
                ),
                if (widget.studies.length > 1)
                  DropdownButton<int>(
                    isExpanded: true,
                    value: _chapter,
                    items: [
                      for (var i = 0; i < widget.studies.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            '${i + 1}. ${widget.studies[i].title}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _chapter = v!;
                      _step = 0;
                    }),
                  )
                else
                  Text(study.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: [
                    for (var i = 1; i < study.steps.length; i++)
                      InkWell(
                        borderRadius: BorderRadius.circular(panelRadius),
                        onTap: () => _go(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: i == _step
                              ? BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.3,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    panelRadius,
                                  ),
                                )
                              : null,
                          child: Text(label(i)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: p.cardBox(),
                  child: Text(
                    step.comment.isEmpty
                        ? (_step == 0
                              ? 'Step through the moves with the arrows.'
                              : 'No comment on this move.')
                        : step.comment,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: p.raised,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Start',
                  onPressed: _step == 0 ? null : () => _go(0),
                  icon: const Icon(Icons.first_page),
                ),
                IconButton(
                  tooltip: 'Previous',
                  onPressed: _step == 0 ? null : () => _go(_step - 1),
                  icon: const Icon(Icons.arrow_back),
                ),
                IconButton(
                  tooltip: 'Next',
                  onPressed: _step == study.steps.length - 1
                      ? null
                      : () => _go(_step + 1),
                  icon: const Icon(Icons.arrow_forward),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
