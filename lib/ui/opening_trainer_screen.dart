import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../analysis/insights.dart' show openingName;
import '../analysis/review.dart' show GameReview;
import '../chess/chess_game.dart';
import '../analysis/openings.dart';
import '../audio/sounds.dart';
import '../online/online_games.dart';
import '../storage/game_store.dart';
import '../training/opening_drill.dart';
import '../training/opening_judge.dart';
import '../training/refutation.dart';
import '../training/remediation.dart' show OpeningFocus;
import '../training/training_controller.dart' show MoveFeedback;
import 'board/feedback_board.dart';
import 'insights_setup.dart' show BulkProgress, startBulkReview;
import 'opening_fix_screen.dart';
import 'repertoire_panel.dart';
import 'services.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart' show PlyTabs;

/// Drills the openings from the player's own recent games.
class OpeningTrainerScreen extends StatefulWidget {
  const OpeningTrainerScreen({super.key, this.loadGames, this.focus});

  /// A colour and opening to start on (from Insights).
  final OpeningFocus? focus;

  /// Replaces the download of the player's games in tests.
  final Future<List<OnlineGame>> Function()? loadGames;

  @override
  State<OpeningTrainerScreen> createState() => _OpeningTrainerScreenState();
}

class _OpeningTrainerScreenState extends State<OpeningTrainerScreen> {
  Side _side = Side.white;
  List<OnlineGame>? _games;
  OpeningBook? _book;
  Repertoire? _repertoire;
  OpeningDrill? _drill;

  /// The mistakes in the saved games with the chosen colour, by opening, and
  /// how many of those games have been analysed.
  List<OpeningMistakes> _mistakes = const [];
  int _analysed = 0, _saved = 0;
  int _tries = 0;
  DemoPlayer? _player;
  GameStore? _store;

  /// The imported repertoires are on screen, not the player's games.
  bool _studies = false;
  bool _loading = false;
  String? _error;

  /// The player's own games saved on this PC, with the colour they had. The
  /// trainer starts from these, so it works offline.
  List<(ChessGame, Side, GameReview?)>? _local;
  bool _prepared = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prepared) return;
    _prepared = true;
    _side = widget.focus?.side ?? _side;
    // Games analysed while the page is open show up by themselves.
    _store = Services.of(context).store..addListener(_refresh);
    _prepare();
  }

  @override
  void dispose() {
    _store?.removeListener(_refresh);
    _player?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted || _book == null) return;
    _local = _mine();
    _findMistakes();
    setState(() {});
  }

  List<(ChessGame, Side, GameReview?)> _mine() {
    final s = Services.of(context);
    final p = s.settings.profile;
    final key = p == null ? null : profileKey(p.site, p.username);
    return [
      for (final g in s.store.games)
        if (g.myColor != null && (key == null || g.profile == key))
          (g.game, g.myColor!, g.review),
    ];
  }

  void _findMistakes() {
    final mine = [
      for (final (g, side, r)
          in _local ?? const <(ChessGame, Side, GameReview?)>[])
        if (side == _side) (g, r),
    ];
    _saved = mine.length;
    _analysed = mine.where((x) => x.$2?.complete ?? false).length;
    _mistakes = findOpeningMistakes(mine, _side, _book!);
    // The opening Insights sent the player here for comes first.
    final family = widget.focus?.family;
    if (family != null) {
      _mistakes = [
        ..._mistakes.where((m) => m.name == family),
        ..._mistakes.where((m) => m.name != family),
      ];
    }
  }

  Future<void> _prepare() async {
    final s = Services.of(context);
    final mine = _mine();
    if (mine.isEmpty) return;
    final book = s.analysis.book ?? await OpeningBook.load();
    if (!mounted) return;
    _book = book;
    _local = mine;
    _build();
    if (widget.focus != null && _repertoire!.count > 0) _start();
  }

  Future<void> _load() async {
    final services = Services.of(context);
    final profile = services.settings.profile;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final book = services.analysis.book ?? await OpeningBook.load();
      final List<OnlineGame> games;
      if (widget.loadGames != null) {
        games = await widget.loadGames!();
      } else {
        final feed = GameFeed(profile!.site, profile.username, pageSize: 100);
        await feed.loadMore();
        games = feed.games;
      }
      if (!mounted) return;
      _book = book;
      _games = games;
      _build();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load your games: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The repertoire for the chosen side, from the loaded games.
  void _build() {
    final names = Services.of(context).settings.myNames;
    var pool = _games != null
        ? [
            for (final g in _games!)
              if (GameStore.detectColor(g.game, names) == _side) g.game,
          ]
        : [
            for (final (g, side, _)
                in _local ?? const <(ChessGame, Side, GameReview?)>[])
              if (side == _side) g,
          ];
    final family = widget.focus?.family;
    if (family != null) {
      final same = [
        for (final g in pool)
          if (openingName(g, book: _book)?.split(':').first.trim() == family) g,
      ];
      if (same.isNotEmpty) pool = same;
    }
    setState(() {
      _repertoire = Repertoire(pool, _side, _book!);
      _findMistakes();
      _drop();
      _drill = null;
    });
  }

  void _drop() {
    _player?.cancel();
    _player = null;
  }

  void _start() => setState(() {
    _drop();
    _drill = OpeningDrill(
      _repertoire!,
      evaluate: openingEvaluator(Services.of(context)),
    );
  });

  Future<void> _fixMistake(OpeningMistake m) async {
    await openOpeningFix(context, m, _book!);
    if (mounted) setState(() {}); // show the new progress
  }

  void _why() {
    final (before, move, j) = _drill!.mistake!;
    final demo = refutationFrom(before, move, j.replyPv);
    if (demo == null) return;
    _drop();
    final sound = Services.of(context).sound;
    final p = DemoPlayer(
      demo,
      sound: (x) => unawaited(sound?.play(x)),
      instant: MediaQuery.disableAnimationsOf(context),
    )..play();
    setState(() => _player = p);
  }

  Future<void> _move(NormalMove m) async {
    final drill = _drill!;
    final before = drill.position;
    final sound = Services.of(context).sound;
    final going = drill.play(m);
    setState(() {});
    final verdict = await going;
    if (!mounted || !identical(drill, _drill) || verdict == null) return;
    if (verdict == OpeningVerdict.mistake) {
      unawaited(sound?.play(Sfx.wrong));
    } else if (verdict.passes) {
      // The drill has already answered: play your move, then the reply.
      final mine = moveSound(before, m);
      final between = before.play(m);
      final reply = drill.position.fen == between.fen ? null : drill.lastMove;
      unawaited(
        reply == null
            ? sound?.play(mine)
            : sound?.play(moveSound(between, reply), after: mine),
      );
    }
    setState(() => _tries++);
  }

  /// The mistakes by opening, or what is missing to find them.
  List<Widget> _mistakeList(BuildContext context) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final profile = s.settings.profile;
    final bulk = s.bulk;
    final waiting = _saved - _analysed;
    return [
      const SizedBox(height: 16),
      Text('Opening mistakes', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      Text(
        _saved == 0
            ? 'Analyse your games to see the opening mistakes in them.'
            : _mistakes.isEmpty && _analysed > 0
            ? 'None in your $_analysed analysed '
                  '${_analysed == 1 ? 'game' : 'games'} with this colour. '
                  'Book moves and matters of taste are not counted.'
            : 'Moves outside the book that lost '
                  '${openingMistakeLoss.round()} points of winning chances or '
                  'more in your first 10 moves.',
        style: muted,
      ),
      if (waiting > 0 || _saved == 0) ...[
        const SizedBox(height: 6),
        if (waiting > 0)
          Text(
            '$waiting of your $_saved games with this colour '
            '${waiting == 1 ? 'is' : 'are'} not analysed yet.',
            style: muted,
          ),
        if (bulk != null && profile != null)
          ListenableBuilder(
            listenable: bulk,
            builder: (context, _) => bulk.running
                ? BulkProgress(bulk: bulk)
                : Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(
                        startBulkReview(s, profile.site, profile.username, 50),
                      ),
                      icon: const Icon(Icons.insights, size: 18),
                      label: const Text('Analyse my last 50 games'),
                    ),
                  ),
          ),
      ],
      for (final g in _mistakes.take(8)) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          decoration: p.cardBox(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(g.name, style: theme.textTheme.titleSmall),
                  ),
                  if (g.eco.isNotEmpty) Text(g.eco, style: muted),
                ],
              ),
              for (final m in g.items.take(4))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${m.before.fullmoves}${_side == Side.white ? '.' : '…'} '
                    '${m.san}',
                  ),
                  subtitle: Text(
                    '${m.count} game${m.count == 1 ? '' : 's'} · '
                    'lost ${m.loss.round()} points',
                  ),
                  trailing: TextButton(
                    onPressed: () => _fixMistake(m),
                    child: Text(switch (s.settings.openingRuns[m.key]) {
                      null || 0 => 'Fix',
                      >= OpeningFix.runsToLearn => 'Learned',
                      final n => 'Fix · $n/${OpeningFix.runsToLearn}',
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final profile = services.settings.profile;
    final drill = _drill;
    final r = _repertoire;
    final last = drill?.lastMove;
    final wrong = drill?.mistake;
    final games = LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 760;
        final size = max(
          240.0,
          min(
            wide ? c.maxWidth - 412 : c.maxWidth - 32,
            wide ? c.maxHeight - 32 : c.maxHeight * 0.55,
          ),
        );
        final board = SizedBox.square(
          dimension: size,
          child: FeedbackBoard(
            position: drill?.position ?? Chess.initial,
            orientation: _side,
            showCoordinates: services.settings.showCoordinates,
            lastMove: last is NormalMove ? (last.from, last.to) : null,
            feedback: wrong == null ? MoveFeedback.none : MoveFeedback.wrong,
            feedbackId: _tries,
            markMove: wrong == null ? null : (wrong.$2.from, wrong.$2.to),
            demo: _player,
            onDemoCancel: () => setState(() => _player = null),
            onMove: drill != null && drill.finished == null && !drill.checking
                ? _move
                : null,
          ),
        );
        final panel = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<Side>(
              segments: const [
                ButtonSegment(value: Side.white, label: Text('As White')),
                ButtonSegment(value: Side.black, label: Text('As Black')),
              ],
              selected: {_side},
              onSelectionChanged: (s) {
                _side = s.first;
                _games == null && _local == null ? setState(() {}) : _build();
              },
            ),
            const SizedBox(height: 12),
            if (profile == null && widget.loadGames == null)
              Text(
                'Load your Chess.com or Lichess games on the analysis board '
                'first, so kiv knows which games are yours.',
                style: muted,
              )
            else if (_games == null)
              // The main action only while there is nothing to drill yet.
              (r != null && r.count > 0
                  ? OutlinedButton.icon
                  : FilledButton.icon)(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.download, size: 18),
                label: Text(
                  _loading
                      ? 'Loading your games…'
                      : 'Load my recent games'
                            '${profile == null ? '' : ' (${profile.username})'}',
                ),
              ),
            if (_error != null)
              Text(
                _error!,
                style: muted?.copyWith(color: theme.colorScheme.error),
              ),
            if (r != null) ...[
              Text(
                r.count == 0
                    ? 'No games with this colour among the recent ones.'
                    : 'Built from ${r.count} of your games.',
                style: muted,
              ),
              const SizedBox(height: 10),
              if (r.count > 0)
                FilledButton.icon(
                  onPressed: _start,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(drill == null ? 'Drill my openings' : 'New line'),
                ),
            ],
            if (drill != null) ...[
              const SizedBox(height: 12),
              if (drill.openingName != null)
                Text(drill.openingName!, style: theme.textTheme.titleSmall),
              if (drill.message != null)
                Text(
                  drill.message!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: wrong != null ? theme.colorScheme.error : null,
                  ),
                ),
              Text(
                drill.checking
                    ? 'Checking your move…'
                    : drill.finished ?? 'Your move.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (wrong != null)
                    OutlinedButton.icon(
                      onPressed: _why,
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text('See why my move fails'),
                    ),
                  if (drill.finished == null)
                    OutlinedButton.icon(
                      onPressed: () => setState(drill.showMoves),
                      icon: const Icon(Icons.menu_book_outlined, size: 18),
                      label: const Text('Show book moves'),
                    ),
                ],
              ),
            ],
            if (_book != null) ..._mistakeList(context),
          ],
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    board,
                    const SizedBox(width: 24),
                    SizedBox(width: 340, child: panel),
                  ],
                )
              : Column(children: [board, const SizedBox(height: 16), panel]),
        );
      },
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Opening trainer')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ListenableBuilder(
                  listenable: services.repertoires,
                  builder: (context, _) {
                    final due = services.repertoires.dueCount;
                    return PlyTabs<bool>(
                      tabs: {
                        false: 'Your games',
                        true: due == 0
                            ? 'Repertoires'
                            : 'Repertoires · $due due',
                      },
                      selected: _studies,
                      onSelected: (v) => setState(() => _studies = v),
                    );
                  },
                ),
              ),
            ),
          ),
          Expanded(child: _studies ? const RepertoirePanel() : games),
        ],
      ),
    );
  }
}
