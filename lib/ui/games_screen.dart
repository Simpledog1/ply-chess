import 'package:dartchess/dartchess.dart' show Piece, Role, Side;
import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../online/online_games.dart';
import '../online/profiles.dart';
import '../storage/game_store.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import 'board/chess_board.dart';
import 'import_export.dart';
import 'library/library_screen.dart' show openPgnStudy;
import 'player_avatar.dart';
import 'player_database_screen.dart';
import 'services.dart';

class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  final _results = <String>{};
  Side? _color;
  String? _speed;
  String _query = '';

  /// Profile filter: null = all, '' = imported games, else a profile key.
  String? _profile;

  /// The other ways to a game: studies and other players.
  static final _tools = <(IconData, String, void Function(BuildContext))>[
    (Icons.menu_book_outlined, 'Open a PGN study', openPgnStudy),
    (Icons.person_search_outlined, 'Player database', openPlayerDatabase),
  ];

  bool _matches(SavedGame g) {
    if (_results.isNotEmpty && !_results.contains(g.myResult)) return false;
    if (_color != null && g.myColor != _color) return false;
    if (_speed != null && g.speed != _speed) return false;
    if (_profile != null && (g.profile ?? '') != _profile) return false;
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      final hay = [
        g.title,
        g.headers['Event'],
        g.headers['Opening'],
        g.headers['Site'],
      ].whereType<String>().join(' ').toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.store,
        s.settings,
        s.analysis.bookLoaded,
        // Pictures appear as they arrive.
        ?s.profiles,
      ]),
      builder: (context, _) {
        final all = s.store.games.toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final shown = all.where(_matches).toList();
        final speeds =
            all.map((g) => g.speed).whereType<String>().toSet().toList()
              ..sort();
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Games'),
            actions: [
              if (MediaQuery.sizeOf(context).width >= desktopWidth)
                for (final (icon, label, open) in _tools)
                  TextButton.icon(
                    onPressed: () => open(context),
                    icon: Icon(icon, size: 18),
                    label: Text(label),
                  )
              else
                PopupMenuButton<void Function(BuildContext)>(
                  tooltip: 'More ways to open games',
                  onSelected: (open) => open(context),
                  itemBuilder: (_) => [
                    for (final (_, label, open) in _tools)
                      PopupMenuItem(value: open, child: Text(label)),
                  ],
                ),
              const SizedBox(width: 8),
            ],
          ),
          // Without local history an imported game just opens on the board.
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showImportSheet(context, saveSingle: true),
            icon: const Icon(Icons.add),
            label: const Text('Import'),
          ),
          body: all.isEmpty
              ? Column(
                  children: [
                    const HistoryStatus(dismissible: true),
                    Expanded(
                      child: _Empty(
                        history: s.settings.saveHistory,
                        onImport: () =>
                            showImportSheet(context, saveSingle: true),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    const HistoryStatus(dismissible: true),
                    if (s.store.loadError != null)
                      MaterialBanner(
                        content: Text(s.store.loadError!),
                        actions: const [SizedBox()],
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search players, event, opening',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => setState(() => _query = v.trim()),
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          for (final r in const ['win', 'loss', 'draw'])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(
                                  '${r[0].toUpperCase()}${r.substring(1)}',
                                ),
                                selected: _results.contains(r),
                                onSelected: (v) => setState(
                                  () =>
                                      v ? _results.add(r) : _results.remove(r),
                                ),
                              ),
                            ),
                          for (final c in Side.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(
                                  c == Side.white ? 'As White' : 'As Black',
                                ),
                                selected: _color == c,
                                onSelected: (v) =>
                                    setState(() => _color = v ? c : null),
                              ),
                            ),
                          for (final key in s.store.countsByProfile().keys)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(profileLabel(key)),
                                selected: _profile == (key ?? ''),
                                onSelected: (v) => setState(
                                  () => _profile = v ? (key ?? '') : null,
                                ),
                              ),
                            ),
                          for (final sp in speeds)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: FilterChip(
                                label: Text(sp),
                                selected: _speed == sp,
                                onSelected: (v) =>
                                    setState(() => _speed = v ? sp : null),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_results.isNotEmpty || _color != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Result and colour filters only match games where your colour is known.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Expanded(
                      child: shown.isEmpty
                          ? const Center(
                              child: Text('No games match these filters'),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(bottom: 88),
                              itemCount: shown.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1, indent: 16),
                              itemBuilder: (context, i) => _GameTile(shown[i]),
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

/// The opponent's picture, marked with how the game went for the user.
class _ResultAvatar extends StatelessWidget {
  const _ResultAvatar(this.game);
  final SavedGame game;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final p = PlyPalette.of(context);
    // Only names from a Chess.com or Lichess game are looked up.
    final colour = switch (game.myColor) {
      Side.white => 'Black',
      Side.black => 'White',
      null => null,
    };
    final name = colour == null ? null : game.headers[colour];
    final site = name == null || name == '?' ? null : gameSite(game.headers);
    if (site != null) s.profiles?.request(site, name!);
    final profile = site == null ? null : s.profiles?.lookup(site, name!);
    final (label, icon, color) = switch (game.myResult) {
      'win' => ('Won', Icons.check, classColor(MoveClass.best)),
      'loss' => ('Lost', Icons.close, classColor(MoveClass.blunder)),
      'draw' => ('Draw', Icons.drag_handle, classColor(MoveClass.forced)),
      _ => (null, null, null),
    };
    final picture = PlayerAvatar(
      image: s.profiles?.avatarOf(profile),
      size: 36,
    );
    if (label == null) return picture;
    return Tooltip(
      message: label,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          picture,
          Positioned(
            right: -5,
            bottom: -4,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: badgeColors(context, color!).$1,
                shape: BoxShape.circle,
                border: Border.all(color: p.background, width: 2),
              ),
              child: Icon(
                icon,
                size: 11,
                color: badgeColors(context, color).$2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onImport, required this.history});
  final VoidCallback onImport;
  final bool history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: 0.5,
              child: PieceImage(
                const Piece(color: Side.white, role: Role.knight),
                size: 72,
              ),
            ),
            const SizedBox(height: 12),
            Text('No saved games yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              history
                  ? 'Games you analyse are saved here automatically. You can '
                        'also import PGN files.'
                  : 'Local history is off, so nothing is kept after Ply '
                        'closes. Turn it on to keep reviewed games and build '
                        'Insights over time.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (history)
              FilledButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.add),
                label: const Text('Import games'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Your accuracy in a game: a small bar and the figure.
class _AccuracyPill extends StatelessWidget {
  const _AccuracyPill(this.accuracy);
  final double accuracy;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return Tooltip(
      message: 'Your accuracy',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: p.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              child: PlyComparisonBar(
                fraction: accuracy / 100,
                color: chartColor(context),
              ),
            ),
            const SizedBox(width: Space.sm),
            SizedBox(
              width: 34,
              child: Text(
                '${accuracy.toStringAsFixed(0)}%',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile(this.g);
  final SavedGame g;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final r = g.review;
    final reviewed = r != null && r.matches(g.game);
    double? acc;
    if (reviewed && g.myColor != null) {
      acc = summarize(
        reviewMoves(
          g.game,
          r,
          s.settings.thresholds,
          options: s.settings.classOptions,
          book: s.analysis.book,
        ),
        g.myColor!,
      ).accuracy;
    }
    final d = g.date;
    final subtitle = [
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      ?g.speed,
      g.game.result,
      '${(g.game.length + 1) ~/ 2} moves',
      if (g.myColor != null)
        'you: ${g.myColor == Side.white ? 'White' : 'Black'}',
    ].join(' · ');
    return ListTile(
      onTap: () => s.review(g),
      leading: _ResultAvatar(g),
      title: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 2),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (acc != null)
            _AccuracyPill(acc)
          else if (r != null && !r.complete)
            const Tooltip(
              message: 'Partial review',
              child: Icon(Icons.hourglass_bottom, size: 18),
            )
          else if (reviewed)
            const Tooltip(
              message: 'Reviewed',
              child: Icon(Icons.check_circle_outline, size: 18),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'edit':
                  await editGameDetails(context, g);
                case 'copy':
                  await copyText(context, g.pgn, 'PGN');
                case 'export':
                  await savePgnFile(context, g.pgn, g.title);
                case 'delete':
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete game?'),
                      content: Text(
                        '"${g.title}" and its review will be removed from this device.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await s.store.delete(g.id);
                    if (s.analysis.savedId == g.id) s.analysis.savedId = null;
                  }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit details')),
              PopupMenuItem(value: 'copy', child: Text('Copy PGN')),
              PopupMenuItem(value: 'export', child: Text('Export PGN file')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Edits PGN headers and which side the user played.
Future<void> editGameDetails(BuildContext context, SavedGame g) async {
  final s = Services.of(context);
  const fields = [
    'White',
    'Black',
    'WhiteElo',
    'BlackElo',
    'Event',
    'Site',
    'Date',
    'TimeControl',
    'Opening',
  ];
  final ctrls = {
    for (final f in fields)
      f: TextEditingController(
        text: g.headers[f] == '?' ? '' : g.headers[f] ?? '',
      ),
  };
  var result = g.game.result;
  Side? color = g.myColor;
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Game details'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: ctrls[f],
                      decoration: InputDecoration(
                        labelText: f == 'Date' ? 'Date (YYYY.MM.DD)' : f,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                DropdownButtonFormField<String>(
                  initialValue: result,
                  decoration: const InputDecoration(
                    labelText: 'Result',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: '1-0',
                      child: Text('1-0 (White won)'),
                    ),
                    DropdownMenuItem(
                      value: '0-1',
                      child: Text('0-1 (Black won)'),
                    ),
                    DropdownMenuItem(
                      value: '1/2-1/2',
                      child: Text('½-½ (draw)'),
                    ),
                    DropdownMenuItem(value: '*', child: Text('* (unknown)')),
                  ],
                  onChanged: (v) => set(() => result = v ?? result),
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('I played'),
                ),
                const SizedBox(height: 4),
                SegmentedButton<Side?>(
                  segments: const [
                    ButtonSegment(value: Side.white, label: Text('White')),
                    ButtonSegment(value: Side.black, label: Text('Black')),
                    ButtonSegment(value: null, label: Text('Not me')),
                  ],
                  selected: {color},
                  onSelectionChanged: (v) => set(() => color = v.first),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return;
  final h = {...g.headers};
  for (final f in fields) {
    final v = ctrls[f]!.text.trim();
    if (v.isEmpty) {
      if (const ['White', 'Black', 'Event', 'Site', 'Date'].contains(f)) {
        h[f] = f == 'Date' ? '????.??.??' : '?';
      } else {
        h.remove(f);
      }
    } else {
      h[f] = v;
    }
  }
  h['Result'] = result;
  final updated = g.copyWith(
    pgn: g.game.withHeaders(h).toPgn(),
    myColor: color,
    clearMyColor: color == null,
  );
  await s.store.upsert(updated);
  if (s.analysis.savedId == g.id) {
    final a = s.analysis;
    a.load(
      updated.game,
      from: updated,
      atPly: a.ply,
      orientation: a.orientation,
    );
  }
}

/// "Chess.com · magnus" for a profile key, "Imported" for null.
String profileLabel(String? key) {
  if (key == null || key.isEmpty) return 'Imported';
  final i = key.indexOf(':');
  final site = ChessSite.values.where((s) => s.name == key.substring(0, i));
  return '${site.firstOrNull?.label ?? key.substring(0, i)} · ${key.substring(i + 1)}';
}

/// Says plainly whether games are being saved on this PC.
class HistoryStatus extends StatelessWidget {
  const HistoryStatus({super.key, this.dismissible = false});

  /// On Games the banner can be hidden; Settings brings it back.
  final bool dismissible;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    // Listens itself: it is const, so a rebuilding parent would skip it.
    return ListenableBuilder(
      listenable: s.settings,
      builder: (context, _) => _banner(context, s),
    );
  }

  Widget _banner(BuildContext context, Services s) {
    final theme = Theme.of(context);
    final on = s.settings.saveHistory;
    if (dismissible && !s.settings.showHistoryNotice) {
      return const SizedBox.shrink();
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: (on ? theme.colorScheme.primary : theme.colorScheme.outline)
            .withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(on ? Icons.save_outlined : Icons.memory, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              on
                  ? 'Local history is ON: analysed games are saved on this PC.'
                  : 'Local history is OFF: games and analysis are kept in '
                        'memory only.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          TextButton(
            onPressed: () => s.settings.update((x) => x.saveHistory = !on),
            child: Text(on ? 'Turn off' : 'Turn on'),
          ),
          if (dismissible)
            IconButton(
              tooltip: 'Hide this (Settings brings it back)',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () =>
                  s.settings.update((x) => x.showHistoryNotice = false),
            ),
        ],
      ),
    );
  }
}
