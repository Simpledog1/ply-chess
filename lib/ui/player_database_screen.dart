import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';

import '../analysis/bulk_review.dart';
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../online/online_games.dart';
import '../online/player_database.dart';
import 'insights_setup.dart';
import 'analyze_screen.dart';
import 'services.dart';
import '../theme/ply_theme.dart';
import 'dates.dart';

/// Opens the player lookup.
void openPlayerDatabase(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const PlayerDatabaseScreen()));

/// Type a name, get that player's games: how they do with each opening and
/// colour, and every game to open and analyse. Nothing is saved as "you".
class PlayerDatabaseScreen extends StatefulWidget {
  const PlayerDatabaseScreen({super.key, this.database});

  /// Replaced by a fake download in tests.
  final PlayerDatabase? database;

  @override
  State<PlayerDatabaseScreen> createState() => _PlayerDatabaseScreenState();
}

class _PlayerDatabaseScreenState extends State<PlayerDatabaseScreen> {
  late final _db = widget.database ?? PlayerDatabase();
  final _name = TextEditingController();
  ChessSite _site = ChessSite.chessCom;

  /// Null is everything.
  int? _limit = 500;
  Speed? _speed;
  Side? _side;
  String? _opening;

  @override
  void dispose() {
    _db.dispose();
    _name.dispose();
    super.dispose();
  }

  void _search() {
    if (_name.text.trim().isEmpty) return;
    setState(() {
      _speed = null;
      _side = null;
      _opening = null;
    });
    _db.download(_site, _name.text, _limit);
  }

  void _open(PlayerGame g) {
    final services = Services.of(context);
    final ChessGame game;
    try {
      game = ChessGame.fromPgn(g.pgn);
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read that game: ${e.message}')),
      );
      return;
    }
    services.analysis.load(game, orientation: g.side);
    // On top of this page, so going back returns to the same results.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            AnalyzeScreen(onBack: () => Navigator.of(context).pop()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Player database')),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _db,
          Services.of(context).bulk,
          Services.of(context).analysis,
        ]),
        builder: (context, _) {
          final all = [
            for (final g in _db.games)
              if (_speed == null || g.speed == _speed) g,
          ];
          final shown = [
            for (final g in all)
              if ((_side == null || g.side == _side) &&
                  (_opening == null || g.family == _opening))
                g,
          ];
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.all(16),
                    sliver: SliverList.list(
                      children: [
                        _form(context),
                        if (_db.games.isNotEmpty) ..._report(context, all),
                      ],
                    ),
                  ),
                  if (shown.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) => _gameTile(shown[i]),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<ChessSite>(
              segments: [
                for (final s in ChessSite.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {_site},
              onSelectionChanged: (s) => setState(() => _site = s.first),
            ),
            SizedBox(
              width: 240,
              child: TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  isDense: true,
                ),
                onSubmitted: (_) => _search(),
              ),
            ),
            DropdownButton<int?>(
              value: _limit,
              items: const [
                DropdownMenuItem(value: 100, child: Text('Last 100 games')),
                DropdownMenuItem(value: 500, child: Text('Last 500 games')),
                DropdownMenuItem(value: 2000, child: Text('Last 2,000 games')),
                DropdownMenuItem(value: null, child: Text('All games')),
              ],
              onChanged: (v) => setState(() => _limit = v),
            ),
            FilledButton.icon(
              onPressed: _db.loading ? _db.stop : _search,
              icon: Icon(_db.loading ? Icons.stop : Icons.search, size: 18),
              label: Text(_db.loading ? 'Stop' : 'Get games'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_db.loading) ...[
          LinearProgressIndicator(
            value: _limit == null || _db.games.isEmpty
                ? null
                : _db.games.length / _limit!,
          ),
          const SizedBox(height: 6),
        ],
        if (_db.name != null)
          Text(
            '${_db.name} on ${_db.site.label} · ${_db.games.length} games'
            '${_db.loading ? ' so far' : ''}',
            style: theme.textTheme.titleMedium,
          )
        else if (!_db.loading)
          Text('Only public games can be downloaded.', style: muted),
        if (_db.error != null)
          Text(
            _db.error!,
            style: muted?.copyWith(color: theme.colorScheme.error),
          ),
        ..._reviewRow(context, muted),
      ],
    );
  }

  /// "Review my games": engine-reviews the downloaded player's recent games
  /// so Insights can use them.
  List<Widget> _reviewRow(BuildContext context, TextStyle? muted) {
    final s = Services.of(context);
    final bulk = s.bulk;
    final name = _db.name;
    if (bulk == null || name == null || _db.loading || _db.games.isEmpty) {
      return const [];
    }
    final theme = Theme.of(context);
    final waiting = s.analysis.reviewing;
    return [
      const SizedBox(height: 12),
      if (bulk.running)
        BulkProgress(bulk: bulk)
      else ...[
        PopupMenuButton<int>(
          enabled: !waiting,
          tooltip: 'Review my games',
          onSelected: (n) => startBulkReview(s, _db.site, name, n),
          itemBuilder: (_) => [
            for (final n in const [25, 50, 100, 200])
              PopupMenuItem(value: n, child: Text('$n games')),
          ],
          child: IgnorePointer(
            child: FilledButton.tonalIcon(
              onPressed: waiting ? null : () {},
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Review my games'),
            ),
          ),
        ),
        if (waiting)
          Text('Finish the review in Analyze first.', style: muted)
        else if (bulk.message != null)
          Text(
            bulk.message!,
            style: muted?.copyWith(
              color: bulk.phase == BulkPhase.failed
                  ? theme.colorScheme.error
                  : null,
            ),
          )
        else
          Text(
            'Reviews the games with the engine so Insights can find '
            'patterns, and saves them on this PC (turns on local history). '
            'This takes a few minutes.',
            style: muted,
          ),
      ],
    ];
  }

  List<Widget> _report(BuildContext context, List<PlayerGame> games) {
    final theme = Theme.of(context);
    final speeds = {for (final g in _db.games) ?g.speed};
    return [
      const SizedBox(height: 12),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ChoiceChip(
            label: const Text('All speeds'),
            selected: _speed == null,
            onSelected: (_) => setState(() => _speed = null),
          ),
          for (final s in Speed.values)
            if (speeds.contains(s))
              ChoiceChip(
                label: Text(s.label),
                selected: _speed == s,
                onSelected: (_) => setState(() => _speed = s),
              ),
        ],
      ),
      for (final side in Side.values) ...[
        const SizedBox(height: 16),
        _ScoreRow(
          title: side == Side.white ? 'As White' : 'As Black',
          score: Score.of(games.where((g) => g.side == side)),
          bold: true,
        ),
        for (final (family, score) in Score.byOpening(
          games.where((g) => g.side == side),
        ).take(8))
          _ScoreRow(
            title: family,
            score: score,
            selected: _side == side && _opening == family,
            onTap: () => setState(() {
              final same = _side == side && _opening == family;
              _side = same ? null : side;
              _opening = same ? null : family;
            }),
          ),
      ],
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Text(
              _opening == null
                  ? 'Games'
                  : 'Games: $_opening as '
                        '${_side == Side.white ? 'White' : 'Black'}',
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (_opening != null)
            TextButton(
              onPressed: () => setState(() {
                _side = null;
                _opening = null;
              }),
              child: const Text('Show all'),
            ),
        ],
      ),
    ];
  }

  Widget _gameTile(PlayerGame g) {
    final (label, color) = switch (g.outcome) {
      Outcome.win => ('Won', classColor(context, MoveClass.best)),
      Outcome.draw => ('Draw', PlyPalette.of(context).muted),
      Outcome.loss => ('Lost', classColor(context, MoveClass.blunder)),
    };
    return ListTile(
      dense: true,
      leading: SizedBox(
        width: 40,
        child: Text(
          label,
          style: TextStyle(
            color: inkOf(context, color),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(
        'vs ${g.opponent}'
        '${g.opponentRating == null ? '' : ' (${g.opponentRating})'}',
      ),
      subtitle: Text(
        [
          g.side == Side.white ? 'White' : 'Black',
          if (g.speed != null) g.speed!.label,
          if (pgnDate(g.date) case final date when date.isNotEmpty) date,
          g.opening,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _open(g),
    );
  }
}

/// An opening (or colour) with its win, draw and loss share.
class _ScoreRow extends StatelessWidget {
  const _ScoreRow({
    required this.title,
    required this.score,
    this.bold = false,
    this.selected = false,
    this.onTap,
  });

  final String title;
  final Score score;
  final bool bold;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: bold ? FontWeight.w700 : null,
    );
    Widget part(int n, Color c) => n == 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: n,
            child: ColoredBox(color: c),
          );
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected
            ? theme.colorScheme.primary.withValues(alpha: 0.14)
            : null,
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Text(
                title,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: 56, child: Text('${score.games}', style: style)),
            Expanded(
              flex: 3,
              child: Tooltip(
                message:
                    '${score.wins} won · ${score.draws} drawn · '
                    '${score.losses} lost',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        part(score.wins, classColor(context, MoveClass.best)),
                        part(score.draws, p.muted),
                        part(
                          score.losses,
                          classColor(context, MoveClass.blunder),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 52,
              child: Text(
                '${score.percent.round()}%',
                textAlign: TextAlign.right,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
