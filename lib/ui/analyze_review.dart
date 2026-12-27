part of 'analyze_screen.dart';

/// Move number prefix for the move played from [before], e.g. `14.` / `14…`.
String _moveNo(Position before) =>
    '${before.fullmoves}${before.turn == Side.white ? '.' : '…'} ';

/// Players, result and opening of the open game.
class _GameTitle extends StatelessWidget {
  const _GameTitle();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final h = a.game.headers;
    String? name(String k) => h[k] == null || h[k] == '?' ? null : h[k];
    final w = name('White'), b = name('Black');
    final title = w != null && b != null
        ? '$w vs $b'
        : a.game.length == 0
        ? 'Analysis board'
        : 'Game';
    final result = a.game.result;
    final date = name('Date')?.replaceAll('.??', '');
    final sub = [
      if (result != '*') result,
      ?a.openingName,
      if (date != null && !date.startsWith('?')) date,
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        if (sub.isNotEmpty)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
          ),
      ],
    );
  }
}

/// The shown move in two lines: what it was worth, and what to play instead
/// or next. The details are in tooltips.
class _MoveFeedback extends StatelessWidget {
  const _MoveFeedback();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    if (a.preview != null) return const _PreviewBanner();
    if (a.retry != null) {
      return const Padding(
        padding: EdgeInsets.all(Space.sm),
        child: _RetryCard(),
      );
    }

    Widget strip(Widget top, List<Widget> bottom) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          top,
          if (bottom.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: bottom,
            ),
          ],
        ],
      ),
    );

    final next = _nextChip(context, a);
    final l = a.line;
    if (l.length == 0) {
      return strip(Text('Open a game or play a move.', style: muted), [?next]);
    }
    if (a.ply == 0) {
      return strip(Text('Start position', style: theme.textTheme.titleSmall), [
        ?next,
      ]);
    }

    final before = l.positionAt(a.ply - 1);
    final played = l.plies[a.ply - 1];
    final whatIf = a.onWhatIf;
    final m = a.settings.hideClassifications ? null : a.lastMoveReview;

    final header = Row(
      children: [
        if (m != null) ...[
          ClassBadge(m.cls, size: 18),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Row(
            children: [
              MoveText(
                played.san,
                simple: a.settings.simpleNotation,
                prefix: _moveNo(before),
                style: theme.textTheme.titleMedium,
              ),
              if (m != null)
                Flexible(
                  child: Text(
                    ' · ${m.cls.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: classInk(context, m.cls),
                    ),
                  ),
                ),
              if (whatIf)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Tooltip(
                    message: 'Your what-if move',
                    child: Icon(Icons.alt_route, size: 16, color: p.muted),
                  ),
                ),
            ],
          ),
        ),
        if (m != null)
          Tooltip(
            message:
                '${evalWords(m.before)} › ${evalWords(m.after)}\n'
                '+ favours White, − favours Black (in pawns)',
            child: Text(
              '${m.before.label} › ${m.after.label}',
              style: theme.textTheme.labelMedium,
            ),
          ),
      ],
    );

    if (m == null) {
      final best = a.analysisAt(a.ply - 1);
      final bestSan = best?.bestMove == null
          ? null
          : uciLineToSan(before, [best!.bestMove!]).firstOrNull;
      const spinner = SizedBox(
        width: 10,
        height: 10,
        child: CircularProgressIndicator(strokeWidth: 1.5),
      );
      final List<Widget> status;
      if (a.settings.hideClassifications) {
        status = [
          Tooltip(
            message: 'Turn them back on in Analysis settings',
            child: Text('Ratings hidden', style: muted),
          ),
        ];
      } else if (a.checkError != null) {
        status = [
          Tooltip(
            message: a.checkError!,
            child: Text(
              'Could not check this move',
              style: muted?.copyWith(color: theme.colorScheme.error),
            ),
          ),
          TextButton(onPressed: a.retryCheck, child: const Text('Try again')),
        ];
      } else if (whatIf && a.reviewing) {
        status = [spinner, Text('Waiting for game analysis', style: muted)];
      } else if (a.checking) {
        status = [
          spinner,
          Text(
            bestSan == null || best?.bestMove == played.uci
                ? 'Checking…'
                : 'Checking… prefers $bestSan',
            style: muted,
          ),
        ];
      } else if (a.reviewing) {
        status = [spinner, Text('Analysing…', style: muted)];
      } else {
        status = [Text('Not analysed', style: muted)];
      }
      return strip(header, [...status, ?next]);
    }

    final showBest =
        m.bestSan != null &&
        !m.cls.isRoutine &&
        m.cls != MoveClass.best &&
        m.cls != MoveClass.brilliant &&
        m.cls != MoveClass.critical;
    final bestPv = a.analysisAt(a.ply - 1)?.pv ?? const <String>[];
    final details = [
      moveHeadline(m),
      m.explanation,
      for (final t in m.tags) t.label,
      if (m.replyLine.isNotEmpty) 'What follows: ${m.replyLine}',
      m.cls == MoveClass.theory ? 'Opening book' : 'Stockfish depth ${m.depth}',
      if (whatIf) 'Not part of the game',
    ].join('\n');
    return strip(header, [
      Tooltip(
        message: details,
        child: Text(moveVerdict(m), style: muted),
      ),
      if (showBest)
        PlyChip(
          label: 'Best',
          tooltip: 'Better than the move played (preview the line)',
          onTap: bestPv.isEmpty
              ? null
              : () {
                  final at = a.ply - 1;
                  a.goTo(at);
                  a.previewLine(bestPv, 0);
                },
          child: MoveText(
            m.bestSan!,
            simple: a.settings.simpleNotation,
            style: theme.textTheme.labelLarge,
          ),
        ),
      ?next,
    ]);
  }
}

/// Stockfish's choice in the shown position, with how the game's own move
/// compared when it went another way. Null when there is nothing to suggest.
Widget? _nextChip(BuildContext context, AnalysisController a) {
  final pos = a.position;
  final here = a.analysisAt(a.ply);
  if (a.hidesAnswer || pos.isGameOver || here?.bestMove == null) return null;
  final sans = uciLineToSan(pos, here!.pv.isEmpty ? [here.bestMove!] : here.pv);
  if (sans.isEmpty) return null;
  final next = a.ply < a.line.length ? a.line.plies[a.ply] : null;
  final went = next != null && next.uci != here.bestMove
      ? a.reviewAt(a.ply + 1)
      : null;
  final who = pos.turn == Side.white ? 'White' : 'Black';
  return PlyChip(
    label: 'Next',
    tooltip: [
      'Best for $who now: ${here.eval.label}, ${evalWords(here.eval)}',
      formatLine(pos, sans.take(6).toList()),
      if (went != null && !a.settings.hideClassifications)
        '${a.isWhatIf(a.ply + 1) ? 'Your line' : 'The game'} went ${went.san} '
            '(${went.cls.label}, ${went.after.label})',
    ].join('\n'),
    onTap: here.pv.isEmpty ? null : () => a.previewLine(here.pv, 0),
    child: MoveText(
      sans.first,
      simple: a.settings.simpleNotation,
      style: Theme.of(context).textTheme.labelLarge,
    ),
  );
}

/// The what-if line, shown inside the move list right under the game move
/// it branches from: its moves (click to show one), undo, and the way back
/// to the game. It wraps, so a long line grows the scrollable list rather
/// than the window.
class _WhatIfBlock extends StatelessWidget {
  const _WhatIfBlock({required this.currentKey});
  final GlobalKey currentKey;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final v = a.variation;
    if (v == null) return const SizedBox.shrink();
    final p = PlyPalette.of(context);
    return Semantics(
      container: true,
      label: 'What-if line',
      child: Container(
        margin: const EdgeInsets.fromLTRB(36, 2, 0, 4),
        padding: const EdgeInsets.only(left: Space.sm),
        decoration: BoxDecoration(
          color: p.raised.withValues(alpha: 0.5),
          border: Border(left: BorderSide(color: p.muted, width: 2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = a.branch; i < v.length; i++)
                      _WhatIfMove(index: i, currentKey: currentKey),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Take back the last what-if move (Backspace)',
              iconSize: 16,
              onPressed: a.undoWhatIf,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Back to game (Esc)',
              iconSize: 16,
              onPressed: a.backToGame,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

class _WhatIfMove extends StatelessWidget {
  const _WhatIfMove({required this.index, required this.currentKey});
  final int index;
  final GlobalKey currentKey;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final v = a.line;
    final before = v.positionAt(index);
    final m = a.settings.hideClassifications ? null : a.reviewAt(index + 1);
    final current = a.ply == index + 1;
    final first = index == a.branch;
    return Semantics(
      button: true,
      selected: current,
      label: m == null ? 'What-if move' : 'What-if move, ${m.cls.label}',
      child: Tooltip(
        message: m == null ? 'Not rated yet' : m.cls.label,
        child: InkWell(
          key: current ? currentKey : null,
          borderRadius: BorderRadius.circular(6),
          onTap: () => a.goTo(index + 1),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: current
                ? BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                  )
                : null,
            child: MoveText(
              v.plies[index].san,
              simple: a.settings.simpleNotation,
              prefix: before.turn == Side.white || first ? _moveNo(before) : '',
              suffix: m == null ? '' : classSymbol(m.cls),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
                fontWeight: current ? FontWeight.w700 : null,
                color: m != null && m.cls.isError
                    ? classInk(context, m.cls)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The game review, inline: summary, key moments, good moves and learning
/// points. Every item jumps to its position on the board.
class _GameReview extends StatefulWidget {
  const _GameReview({this.summary = true});

  /// Show the result, per-side tiles and graph (the desktop Report view
  /// shows its own versions of these).
  final bool summary;

  @override
  State<_GameReview> createState() => _GameReviewState();
}

class _GameReviewState extends State<_GameReview> {
  static const _short = 3;
  bool _allMoments = false;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final r = a.review;
    if (r == null || r.analysedCount == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Text(
          a.game.length == 0
              ? 'Open a game to see its review.'
              : a.reviewing
              ? 'Analysing…'
              : 'Not analysed yet.',
          style: muted,
        ),
      );
    }
    final hide = a.settings.hideClassifications;
    final me =
        a.saved?.myColor ?? GameStore.detectColor(a.game, a.settings.myNames);
    final moves = a.moveReviews;
    final mine = [
      for (final m in moves)
        if (m != null && (me == null || m.mover == me)) m,
    ];
    final moments = criticalMoments(mine, limit: 5);
    final strong = [
      for (final m in mine)
        if (m.cls == MoveClass.brilliant || m.cls == MoveClass.critical) m,
    ].take(3).toList();
    final lessons = groupLessons(findLessons(a.game, r, moves, side: me));
    String who(Side s) {
      final n = a.game.headers[s == Side.white ? 'White' : 'Black'];
      return n == null || n == '?' ? (s == Side.white ? 'White' : 'Black') : n;
    }

    final result = a.game.result;
    final outcome = switch (result) {
      '1-0' => '${who(Side.white)} won',
      '0-1' => '${who(Side.black)} won',
      '1/2-1/2' => 'Draw',
      _ => null,
    };

    Widget heading(String t, [String? about]) {
      final text = Text(t, style: theme.textTheme.titleSmall);
      return Padding(
        padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
        child: Align(
          alignment: Alignment.centerLeft,
          child: about == null ? text : Tooltip(message: about, child: text),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!r.complete)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Text(
              'Partial: ${r.analysedCount} of ${r.positions.length} positions',
              style: muted?.copyWith(
                color: a.reviewing ? null : theme.colorScheme.error,
              ),
            ),
          ),
        if (widget.summary) ...[
          if (outcome != null)
            Text(
              '$result · $outcome',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final s in Side.values) ...[
                if (s == Side.black) const SizedBox(width: 8),
                Expanded(
                  child: _SideTile(
                    name: who(s),
                    summary: summarize(moves, s),
                    isMe: me == s,
                    hideCounts: hide,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text('Winning chances for White', style: muted),
          const SizedBox(height: 4),
          SizedBox(
            height: 64,
            child: EvalGraph(
              review: r,
              moves: moves,
              current: a.onWhatIf ? a.branch : a.ply,
              onTap: a.goToGame,
              onScrub: (p) => a.goToGame(p, quiet: true),
            ),
          ),
        ],
        if (!hide) ...[
          heading(
            'Key moments',
            '${me == null ? 'The biggest swings in the game.' : 'Your biggest swings as ${me == Side.white ? 'White' : 'Black'}.'}\n'
                'Stockfish depth ${r.depth}; ratings come from the drop in the '
                'mover\'s winning chances.',
          ),
          if (moments.isEmpty) Text('No mistakes found.', style: muted),
          for (final m in _allMoments ? moments : moments.take(_short))
            _MomentRow(m),
          if (moments.length > _short)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _allMoments = !_allMoments),
                child: Text(
                  _allMoments ? 'Show fewer' : 'Show all ${moments.length}',
                ),
              ),
            ),
          if (a.canRetry)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: a.startRetry,
                  icon: const Icon(Icons.psychology_alt_outlined, size: 18),
                  label: Text(
                    'Learn from your mistakes (${a.retryCandidates.length})',
                  ),
                ),
              ),
            ),
          if (strong.isNotEmpty) ...[
            heading('Well played'),
            for (final m in strong) _MomentRow(m),
          ],
        ],
        if (lessons.isNotEmpty)
          ExpansionTile(
            title: Text('Learning points', style: theme.textTheme.titleSmall),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (kind, items) in lessons)
                for (final l in items)
                  _LinkRow(
                    title: kind.label,
                    text: l.text,
                    onTap: () => a.goToGame(l.ply + 1),
                  ),
            ],
          ),
        // The desktop Report view has this in the More menu.
        if (widget.summary &&
            r.complete &&
            r.depth < a.settings.deepReviewDepth &&
            !a.reviewing)
          Align(
            alignment: Alignment.centerLeft,
            child: Tooltip(
              message:
                  'Re-checks every position at depth '
                  '${a.settings.deepReviewDepth}. Slower, a little more '
                  'reliable in sharp positions.',
              child: OutlinedButton.icon(
                onPressed: () =>
                    a.startReview(depth: a.settings.deepReviewDepth),
                icon: const Icon(Icons.manage_search, size: 18),
                label: const Text('Deeper review'),
              ),
            ),
          ),
      ],
    );
  }
}

class _SideTile extends StatelessWidget {
  const _SideTile({
    required this.name,
    required this.summary,
    required this.isMe,
    required this.hideCounts,
  });
  final String name;
  final SideSummary summary;
  final bool isMe;
  final bool hideCounts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final acc = summary.accuracy;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: p.cardBox(accent: isMe ? theme.colorScheme.primary : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isMe ? '$name (you)' : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(color: p.muted),
          ),
          Tooltip(
            message: accuracyNote,
            child: Text(
              acc == null ? '–' : '${acc.toStringAsFixed(0)}% accuracy',
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (!hideCounts) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final c in [
                  MoveClass.inaccuracy,
                  MoveClass.mistake,
                  MoveClass.blunder,
                ])
                  Tooltip(
                    message: '${summary.counts[c]} × ${c.label}',
                    child: Text(
                      '${summary.counts[c]} ${classSymbol(c)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: classInk(context, c),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A rated move in the review: jumps to it, or to the position before it to
/// look for the better move.
class _MomentRow extends StatelessWidget {
  const _MomentRow(this.m);
  final MoveReview m;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final selected = !a.onWhatIf && a.ply == m.ply + 1;
    final before = a.game.positionAt(m.ply);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Material(
        color: selected ? p.raised : Colors.transparent,
        borderRadius: BorderRadius.circular(controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: () => a.goToGame(m.ply + 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            child: Row(
              children: [
                ClassBadge(m.cls, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          MoveText(
                            m.san,
                            simple: a.settings.simpleNotation,
                            prefix: _moveNo(before),
                            suffix: classSymbol(m.cls),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            m.cls.label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: classInk(context, m.cls),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        m.cls.isError && m.bestSan != null
                            ? '${m.before.label} › ${m.after.label} · '
                                  'better was ${m.bestSan}'
                            : moveHeadline(m),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (m.cls.isError)
                  IconButton(
                    tooltip:
                        'Go to the position before it and find the '
                        'better move',
                    onPressed: () => m.cls.isSerious
                        ? a.startRetry(at: m)
                        : a.goToGame(m.ply),
                    icon: const Icon(Icons.lightbulb_outline, size: 20),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.title,
    required this.text,
    required this.onTap,
  });
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.school_outlined, size: 16, color: p.muted),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Retry mode: find the better move in the positions where a mistake or
/// blunder was played, like a puzzle.
class _RetryCard extends StatelessWidget {
  const _RetryCard();

  static const _pieces = {
    'K': 'king',
    'Q': 'queen',
    'R': 'rook',
    'B': 'bishop',
    'N': 'knight',
  };

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final r = a.retry!;
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final side = a.orientation == Side.white ? 'White' : 'Black';

    var title = '', text = '';
    final actions = <Widget>[];
    Widget button(String label, VoidCallback f, {bool primary = false}) =>
        primary
        ? FilledButton(onPressed: f, child: Text(label))
        : OutlinedButton(onPressed: f, child: Text(label));

    if (r.finished) {
      title = 'Finished';
      text =
          'You found the better move in ${r.found} of ${r.moves.length} '
          'positions.';
      actions.add(button('Done', a.exitRetry, primary: true));
    } else {
      final m = r.current;
      final best = m.bestSan!;
      final intro = 'You played ${m.san} (${m.cls.label.toLowerCase()}) here.';
      title = 'Find a better move · ${r.index + 1} of ${r.moves.length}';
      switch (r.phase) {
        case RetryPhase.asking:
          text = '$intro Play the best move for $side.';
        case RetryPhase.wrong:
          text = r.wrongSan == m.san
              ? 'That is the move you played. Try another one.'
              : '${r.wrongSan} is not the best move. Try again.';
        case RetryPhase.solved:
          text = 'Correct! $best was the best move.';
        case RetryPhase.shown:
          text = 'The best move was $best.';
      }
      if (r.awaitingMove) {
        if (r.hinted) {
          final piece =
              _pieces[best[0]] ?? (best.startsWith('O') ? null : 'pawn');
          text = '$text Hint: ${piece == null ? 'castle' : 'move a $piece'}.';
        }
        actions
          ..add(button('Hint', r.hinted ? () {} : a.retryHint))
          ..add(button('Show solution', a.retryShowSolution))
          ..add(button('Skip', a.retryNext));
      } else {
        actions.add(
          button(
            r.index + 1 < r.moves.length ? 'Next' : 'Finish',
            a.retryNext,
            primary: true,
          ),
        );
      }
    }
    return _shell(theme, p, a, title, text, muted, actions);
  }

  Widget _shell(
    ThemeData theme,
    PlyPalette p,
    AnalysisController a,
    String title,
    String text,
    TextStyle? muted,
    List<Widget> actions,
  ) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
    decoration: p.cardBox(accent: theme.colorScheme.primary),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.psychology_alt_outlined,
              size: 22,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            IconButton(
              tooltip: 'Back to the game',
              onPressed: a.exitRetry,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8, top: 2),
          child: Text(text, style: muted),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Wrap(spacing: 8, runSpacing: 6, children: actions),
        ),
      ],
    ),
  );
}
