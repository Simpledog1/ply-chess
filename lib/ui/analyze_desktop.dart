part of 'analyze_screen.dart';

/// Desktop: the board on the left, taking most of the width, and the Game
/// Analysis panel on the right (games, report, analysis, move controls).
class _DesktopLayout extends StatelessWidget {
  const _DesktopLayout({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final panel = _sidePanelWidth(width);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) =>
                  Center(child: _BoardArea(maxHeight: c.maxHeight)),
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: panel,
            decoration: p.panelBox(),
            clipBehavior: Clip.antiAlias,
            child: const _SidePanel(),
          ),
        ],
      ),
    );
  }
}

/// Width of the right-hand panel for a window [width] wide.
double _sidePanelWidth(double width) => width >= 1500
    ? 460.0
    : width >= 1250
    ? 420.0
    : width >= 1000
    ? 384.0
    // Window widths near the desktop minimum, minus the rail.
    : 356.0;

enum _View { games, report, analysis }

/// The Game Analysis panel. Games lists the loaded profile's games and the
/// PGN/FEN imports; Report summarises the analysed game; Analysis rates the
/// shown move, suggests the next one and holds the moves and what-if line.
class _SidePanel extends StatefulWidget {
  const _SidePanel();

  @override
  State<_SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<_SidePanel> {
  final _currentKey = GlobalKey();
  String _lastShown = '';
  _View? _view;
  ChessGame? _lastGame;
  bool _hadVariation = false;
  GamesBrowser? _browser;
  Object? _lastFeed;
  String? _lastError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = Services.of(context).browser;
    if (b != _browser) {
      _browser?.removeListener(_onBrowser);
      _browser = b..addListener(_onBrowser);
      _lastFeed = b.feed;
      _lastError = b.error;
    }
  }

  @override
  void dispose() {
    _browser?.removeListener(_onBrowser);
    super.dispose();
  }

  /// Loading games (top bar or Load more) shows them.
  void _onBrowser() {
    final b = _browser!;
    final changed =
        b.loading || !identical(b.feed, _lastFeed) || b.error != _lastError;
    _lastFeed = b.feed;
    _lastError = b.error;
    if (changed && _view != _View.games && mounted) {
      setState(() => _view = _View.games);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    // Opening a game shows its report; free-play moves show the analysis.
    if (_lastGame != null && !identical(a.game, _lastGame)) {
      _view = a.freePlay ? _View.analysis : _View.report;
    }
    _lastGame = a.game;
    // A new what-if line is only visible in the Analysis view.
    final hasVariation = a.variation != null;
    if (hasVariation && !_hadVariation) _view = _View.analysis;
    _hadVariation = hasVariation;
    final view = _view ??= a.game.length == 0 ? _View.games : _View.report;

    if (view == _View.analysis) {
      // Scroll the shown move (game or what-if) into view when it changes.
      // Also when the rating card above changes height.
      final shown =
          '${a.ply} ${a.onWhatIf} ${a.variation?.length} '
          '${a.checking} ${a.lastMoveReview != null}';
      if (shown != _lastShown) {
        _lastShown = shown;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _currentKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 120),
              alignment: 0.5,
            );
          }
        });
      }
    } else {
      _lastShown = '';
    }

    void show(_View v) => setState(() => _view = v);
    final reviewed = a.review?.analysedCount ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PanelToolbar(
          games: view == _View.games,
          onGames: () => show(
            view == _View.games && a.game.length > 0
                ? _View.report
                : _View.games,
          ),
        ),
        if (a.reviewing)
          Tooltip(
            message:
                'Analysing $reviewed of ${a.game.length + 1} positions · '
                'depth ${a.reviewingDepth}',
            child: LinearProgressIndicator(
              value: reviewed / (a.game.length + 1),
            ),
          ),
        PlyTabs<_View>(
          tabs: const {_View.report: 'Report', _View.analysis: 'Analysis'},
          selected: view,
          onSelected: show,
        ),
        Expanded(
          child: switch (view) {
            _View.games => const _GamesView(),
            _View.report => const _ReportView(),
            _View.analysis => _AnalysisView(currentKey: _currentKey),
          },
        ),
        const Divider(),
        const _Controls(),
      ],
    );
  }
}

/// The desktop panel's one row of controls: games, the analysis action,
/// flip, live engine and everything else.
class _PanelToolbar extends StatelessWidget {
  const _PanelToolbar({required this.games, required this.onGames});
  final bool games;
  final VoidCallback onGames;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Your games and imports',
            isSelected: games,
            onPressed: onGames,
            icon: const Icon(Icons.arrow_back),
            selectedIcon: const Icon(Icons.list_alt),
          ),
          const SizedBox(width: Space.xs),
          const _ReviewAction(),
          const Spacer(),
          IconButton(
            tooltip: 'Flip board (F)',
            onPressed: a.flip,
            icon: const Icon(Icons.swap_vert),
          ),
          const _EngineToggle(),
          _MoreMenu(a: a, full: true),
        ],
      ),
    );
  }
}

/// The analysis action that fits the game's state: analyse, resume or stop.
/// A deeper review is in the More menu.
class _ReviewAction extends StatelessWidget {
  const _ReviewAction();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final r = a.review;
    if (a.reviewing) {
      return TextButton.icon(
        onPressed: a.cancelReview,
        icon: const Icon(Icons.stop, size: 18),
        label: const Text('Stop'),
      );
    }
    if (r != null && r.complete) return const SizedBox.shrink();
    final resume = r != null && r.analysedCount > 0;
    final none = a.game.length == 0;
    return Tooltip(
      message: none
          ? 'Open a game first'
          : 'Stockfish rates every move at depth ${a.settings.reviewDepth}',
      child: FilledButton.icon(
        onPressed: none ? null : a.startReview,
        icon: const Icon(Icons.query_stats, size: 18),
        label: Text(resume ? 'Resume' : 'Analyse'),
      ),
    );
  }
}

/// Recent games of the loaded profile, and the other ways to open a game.
class _GamesView extends StatelessWidget {
  const _GamesView();

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: GameLoader(),
        ),
        Divider(height: 1, color: p.line),
        const Expanded(child: OnlineGameList()),
        Divider(height: 1, color: p.line),
        Padding(
          padding: const EdgeInsets.all(6),
          // Always one line: it shrinks a little in the narrowest panel.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: TextButtonTheme(
              data: TextButtonThemeData(
                style: Theme.of(context).textButtonTheme.style?.copyWith(
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: Space.sm),
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: () => openPlayerDatabase(context),
                    icon: const Icon(Icons.person_search_outlined, size: 18),
                    label: const Text('Player database'),
                  ),
                  TextButton.icon(
                    onPressed: () => pastePgn(context),
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: const Text('Paste PGN'),
                  ),
                  TextButton.icon(
                    onPressed: () => pickPgnFile(context),
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    label: const Text('Open PGN'),
                  ),
                  Tooltip(
                    message: 'Set up a position from a FEN string',
                    child: TextButton.icon(
                      onPressed: () => loadFen(context),
                      icon: const Icon(Icons.grid_on, size: 18),
                      label: const Text('FEN'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The game's results: graph, accuracy, classification counts, key moments
/// and learning points. Only what the analysis actually produced is shown.
class _ReportView extends StatelessWidget {
  const _ReportView();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final r = a.review;
    final has = r != null && r.analysedCount > 0;
    final hide = a.settings.hideClassifications;
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        const _GameTitle(),
        const SizedBox(height: Space.sm),
        if (has) ...[
          Tooltip(
            message:
                'Dots mark inaccuracies, mistakes and blunders. Click or drag '
                'to move the board.',
            child: Text(
              'Winning chances for White',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: PlyPalette.of(context).muted),
            ),
          ),
          const SizedBox(height: Space.xs),
          SizedBox(
            height: 96,
            child: EvalGraph(
              review: r,
              moves: a.moveReviews,
              current: a.onWhatIf ? a.branch : a.ply,
              onTap: a.goToGame,
              onScrub: (p) => a.goToGame(p, quiet: true),
            ),
          ),
          const SizedBox(height: Space.md),
          const _Accuracies(),
          if (!hide) ...[const SizedBox(height: Space.md), const _ClassTable()],
        ],
        const _GameReview(summary: false),
      ],
    );
  }
}

String _playerName(ChessGame g, Side s) {
  final n = g.headers[s == Side.white ? 'White' : 'Black'];
  return n == null || n == '?' ? (s == Side.white ? 'White' : 'Black') : n;
}

/// Each player's accuracy, side by side.
class _Accuracies extends StatelessWidget {
  const _Accuracies();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final partial = !(a.review?.complete ?? false);
    final muted = theme.textTheme.labelMedium?.copyWith(color: p.muted);
    Widget cell(Side s) {
      final acc = summarize(a.moveReviews, s).accuracy;
      return Expanded(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: s == Side.white ? Colors.white : Colors.black,
                    border: Border.all(color: p.muted, width: 0.5),
                  ),
                ),
                const SizedBox(width: Space.xs),
                Flexible(
                  child: Text(
                    _playerName(a.game, s),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                ),
              ],
            ),
            Text(
              acc == null ? '–' : '${acc.toStringAsFixed(1)}%',
              style: theme.textTheme.headlineSmall,
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Tooltip(
          message: partial ? '$accuracyNote\nPartial analysis' : accuracyNote,
          child: Text('Accuracy', style: muted),
        ),
        const SizedBox(height: Space.xs),
        Row(children: [cell(Side.white), cell(Side.black)]),
      ],
    );
  }
}

/// How many moves of each classification each player made. Clicking a
/// count shows that player's next move of that kind.
class _ClassTable extends StatelessWidget {
  const _ClassTable();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final o = a.settings.classOptions;
    final w = summarize(a.moveReviews, Side.white).counts;
    final b = summarize(a.moveReviews, Side.black).counts;
    final classes = [
      for (final c in [
        if (o.brilliant) MoveClass.brilliant,
        if (o.critical) MoveClass.critical,
        MoveClass.best,
        MoveClass.excellent,
        MoveClass.good,
        MoveClass.inaccuracy,
        MoveClass.mistake,
        MoveClass.blunder,
        if (o.theory) MoveClass.theory,
        MoveClass.forced,
      ])
        if (w[c]! + b[c]! > 0) c,
    ];

    void next(MoveClass c, Side s) {
      final ms = [
        for (final m in a.moveReviews)
          if (m != null && m.cls == c && m.mover == s) m,
      ];
      if (ms.isEmpty) return;
      final shown = a.onWhatIf ? -1 : a.ply - 1;
      final m = ms.firstWhere((m) => m.ply > shown, orElse: () => ms.first);
      a.goToGame(m.ply + 1);
    }

    // Past 150% text the names of the ratings need a wider column.
    final names = math.max(96.0, MediaQuery.textScalerOf(context).scale(64));
    final label = theme.textTheme.labelMedium?.copyWith(color: p.muted);
    Widget count(MoveClass c, Side s, int n) => Expanded(
      child: Tooltip(
        message: n == 0
            ? ''
            : 'Show ${_playerName(a.game, s)}\'s next ${c.label.toLowerCase()} '
                  'move',
        child: InkWell(
          borderRadius: BorderRadius.circular(panelRadius),
          onTap: n == 0 ? null : () => next(c, s),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '$n',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: n == 0 ? p.muted : classInk(context, c),
                fontWeight: n == 0 ? null : FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(width: names),
              Expanded(
                child: Text(
                  _playerName(a.game, Side.white),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: label,
                ),
              ),
              const SizedBox(width: 28),
              Expanded(
                child: Text(
                  _playerName(a.game, Side.black),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: label,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          for (final c in classes)
            Row(
              children: [
                SizedBox(
                  width: names,
                  child: Text(
                    c.label,
                    maxLines: 1,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: classInk(context, c),
                    ),
                  ),
                ),
                count(c, Side.white, w[c]!),
                ClassBadge(c, size: 20),
                const SizedBox(width: 8),
                count(c, Side.black, b[c]!),
              ],
            ),
        ],
      ),
    );
  }
}

/// The shown move's feedback and the live engine, fixed at the top; below,
/// the moves with any what-if line.
class _AnalysisView extends StatelessWidget {
  const _AnalysisView({required this.currentKey});
  final GlobalKey currentKey;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _MoveFeedback(),
        const Divider(),
        const _EnginePanel(),
        Expanded(
          child: _WheelStep(
            onStep: (d) => a.goTo(a.ply + d),
            child: ListView(
              padding: const EdgeInsets.all(Space.sm),
              children: [_MoveList(currentKey: currentKey)],
            ),
          ),
        ),
      ],
    );
  }
}
