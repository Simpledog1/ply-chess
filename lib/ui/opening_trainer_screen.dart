import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../analysis/insights.dart' show openingName;
import '../chess/chess_game.dart';
import '../analysis/openings.dart';
import '../audio/sounds.dart';
import '../online/online_games.dart';
import '../storage/game_store.dart';
import '../training/opening_drill.dart';
import '../training/remediation.dart' show OpeningFocus;
import 'board/chess_board.dart';
import 'opening_fix_screen.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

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
  bool _loading = false;
  String? _error;

  /// The player's own games saved on this PC, with the colour they had. The
  /// trainer starts from these, so it works offline.
  List<(ChessGame, Side)>? _local;
  bool _prepared = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prepared) return;
    _prepared = true;
    _side = widget.focus?.side ?? _side;
    _prepare();
  }

  Future<void> _prepare() async {
    final s = Services.of(context);
    final p = s.settings.profile;
    final key = p == null ? null : profileKey(p.site, p.username);
    final mine = [
      for (final g in s.store.games)
        if (g.myColor != null && (key == null || g.profile == key))
          (g.game, g.myColor!),
    ];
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
            for (final (g, side) in _local ?? const <(ChessGame, Side)>[])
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
      _drill = null;
    });
  }

  void _start() => setState(() => _drill = OpeningDrill(_repertoire!));

  Future<void> _fixLeak(BookExit e) async {
    await openOpeningFix(context, e, _openingOf(e));
    if (mounted) setState(() {}); // show the new progress
  }

  String _openingOf(BookExit e) =>
      _repertoire!.book.openingOf(e.game)?.$2 ?? 'unnamed line';

  void _move(NormalMove m) {
    final before = _drill!.position;
    final right = _drill!.play(m);
    final sound = Services.of(context).sound;
    if (!right) {
      unawaited(sound?.play(Sfx.wrong));
    } else {
      // The drill has already answered: play your move, then the reply.
      final mine = moveSound(before, m);
      final between = before.play(m);
      final reply = _drill!.position.fen == between.fen
          ? null
          : _drill!.lastMove;
      unawaited(
        reply == null
            ? sound?.play(mine)
            : sound?.play(moveSound(between, reply), after: mine),
      );
    }
    setState(() {});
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
    return Scaffold(
      appBar: AppBar(title: const Text('Opening trainer')),
      body: LayoutBuilder(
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
            child: ChessBoard(
              position: drill?.position ?? Chess.initial,
              orientation: _side,
              showCoordinates: services.settings.showCoordinates,
              lastMove: last is NormalMove ? (last.from, last.to) : null,
              onMove: drill != null && drill.finished == null ? _move : null,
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
                  'first, so Ply knows which games are yours.',
                  style: muted,
                )
              else if (_games == null)
                FilledButton.icon(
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
                    label: Text(
                      drill == null ? 'Drill my openings' : 'New line',
                    ),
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
                      color: drill.lastWrong ? theme.colorScheme.error : null,
                    ),
                  ),
                Text(
                  drill.finished ?? 'Your move.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (r != null && r.leaks.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Where you leave theory first',
                  style: theme.textTheme.titleSmall,
                ),
                for (final e in r.leaks.take(5))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${e.before.fullmoves}${_side == Side.white ? '.' : '…'} '
                      '${e.san}',
                    ),
                    subtitle: Text(
                      '${e.count} game${e.count == 1 ? '' : 's'} · '
                      '${_openingOf(e)}',
                    ),
                    trailing: TextButton(
                      onPressed: () => _fixLeak(e),
                      child: Text(
                        switch (services.settings.openingRuns[e.key]) {
                          null => 'Fix',
                          >= OpeningFix.runsToLearn => 'Learned',
                          final n => 'Fix · $n/${OpeningFix.runsToLearn}',
                        },
                      ),
                    ),
                  ),
              ],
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
      ),
    );
  }
}
