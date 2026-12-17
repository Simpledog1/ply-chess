part of 'analyze_screen.dart';

/// A finished puzzle on its own analysis board: no player bars, no game
/// report, just the position, the engine and the moves. Back returns to the
/// puzzle, and Analyze is left exactly as it was.
class PuzzleAnalysisScreen extends StatefulWidget {
  const PuzzleAnalysisScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<PuzzleAnalysisScreen> createState() => _PuzzleAnalysisScreenState();
}

class _PuzzleAnalysisScreenState extends State<PuzzleAnalysisScreen> {
  final _currentKey = GlobalKey();
  Listenable? _changes;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    if (_isTyping()) return false;
    return _analysisKey(e, Services.of(context).analysis, back: widget.onBack);
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final p = PlyPalette.of(context);
    _changes ??= Listenable.merge([s.analysis, s.settings, s.engine]);
    final panel = _PuzzlePanel(currentKey: _currentKey, onBack: widget.onBack);
    return _Watch(
      notifier: _changes,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              if (MediaQuery.sizeOf(context).width >= desktopWidth) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => Center(
                            child: _BoardArea(
                              maxHeight: box.maxHeight,
                              players: false,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: _sidePanelWidth(c.maxWidth),
                        decoration: p.panelBox(),
                        clipBehavior: Clip.antiAlias,
                        child: panel,
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: _BoardArea(
                      maxHeight: c.maxHeight * 0.6,
                      players: false,
                    ),
                  ),
                  Expanded(child: panel),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Back, flip and the engine, then the shown move, engine lines and moves.
class _PuzzlePanel extends StatefulWidget {
  const _PuzzlePanel({required this.currentKey, required this.onBack});
  final GlobalKey currentKey;
  final VoidCallback onBack;

  @override
  State<_PuzzlePanel> createState() => _PuzzlePanelState();
}

class _PuzzlePanelState extends State<_PuzzlePanel> {
  String _lastShown = '';

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    // Scroll the shown move (puzzle line or what-if) into view.
    final shown =
        '${a.ply} ${a.onWhatIf} ${a.variation?.length} '
        '${a.checking} ${a.lastMoveReview != null}';
    if (shown != _lastShown) {
      _lastShown = shown;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = widget.currentKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 120),
            alignment: 0.5,
          );
        }
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: Space.xs,
          ),
          child: Row(
            children: [
              Tooltip(
                message: 'Esc',
                child: TextButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back to puzzle'),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Flip board (F)',
                onPressed: a.flip,
                icon: const Icon(Icons.swap_vert),
              ),
              const _EngineToggle(),
            ],
          ),
        ),
        const Divider(),
        Expanded(child: _AnalysisView(currentKey: widget.currentKey)),
        const Divider(),
        const _Controls(),
      ],
    );
  }
}
