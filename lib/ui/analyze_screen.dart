import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../analysis/lessons.dart';
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../engine/engine_service.dart';
import '../online/games_browser.dart';
import '../online/profiles.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';
import '../training/remediation.dart' show mistakePositions;
import 'analysis_controller.dart';
import 'analysis_panels.dart';
import 'board/chess_board.dart';
import 'board/eval_bar.dart';
import 'dates.dart';
import 'game_loader.dart';
import 'games_screen.dart' show editGameDetails;
import 'habit_drill_screen.dart' show openHabitDrill;
import 'import_export.dart';
import 'move_text.dart';
import 'move_words.dart';
import 'online_game_list.dart';
import 'player_avatar.dart';
import 'player_database_screen.dart';
import 'eval_graph.dart';
import 'services.dart';
import 'shortcuts.dart';
import '../theme/ply_theme.dart';
import '../theme/widgets.dart';

part 'analyze_desktop.dart';
part 'analyze_review.dart';
part 'puzzle_analysis.dart';

/// Rebuilds every widget below that calls [watchAnalysis] when the analysis,
/// settings or engine state changes (const widgets included).
class _Watch extends InheritedNotifier<Listenable> {
  const _Watch({required super.notifier, required super.child});
}

/// Turns the mouse wheel (or a trackpad swipe) over [child] into whole steps:
/// down is +1, up is -1.
class _WheelStep extends StatefulWidget {
  const _WheelStep({required this.onStep, required this.child});
  final void Function(int step) onStep;
  final Widget child;

  @override
  State<_WheelStep> createState() => _WheelStepState();
}

class _WheelStepState extends State<_WheelStep> {
  // Small trackpad deltas add up; one wheel notch is a single step.
  double _sum = 0;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (e) {
      if (e is! PointerScrollEvent) return;
      _sum += e.scrollDelta.dy;
      if (_sum.abs() < 40) return;
      widget.onStep(_sum > 0 ? 1 : -1);
      _sum = 0;
    },
    child: widget.child,
  );
}

/// The keys of an analysis board; [back] leaves it. Esc closes a line, then
/// the what-if, then goes back.
Map<KeyCombo, VoidCallback?> _analysisKeys(
  AnalysisController a, {
  VoidCallback? back,
}) {
  void previous() => a.goTo(a.ply - 1);
  void next() => a.goTo(a.ply + 1);
  void start() => a.goTo(0);
  void end() => a.goTo(a.line.length);
  final engine = a.reviewing ? null : a.toggleEngine;
  return {
    for (final k in const [
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.keyH,
    ])
      KeyCombo(k, repeat: true): previous,
    for (final k in const [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.keyD,
      LogicalKeyboardKey.keyL,
    ])
      KeyCombo(k, repeat: true): next,
    const KeyCombo(LogicalKeyboardKey.home): start,
    const KeyCombo(LogicalKeyboardKey.arrowUp): start,
    const KeyCombo(LogicalKeyboardKey.arrowLeft, shift: true): start,
    const KeyCombo(LogicalKeyboardKey.end): end,
    const KeyCombo(LogicalKeyboardKey.arrowDown): end,
    const KeyCombo(LogicalKeyboardKey.arrowRight, shift: true): end,
    const KeyCombo(LogicalKeyboardKey.keyF): a.flip,
    const KeyCombo(LogicalKeyboardKey.keyT): a.toggleThreat,
    const KeyCombo(LogicalKeyboardKey.space): engine,
    const KeyCombo(LogicalKeyboardKey.keyE): engine,
    const KeyCombo(LogicalKeyboardKey.keyP): a.line.length > 0
        ? a.toggleAutoplay
        : null,
    const KeyCombo(LogicalKeyboardKey.backspace, repeat: true):
        a.variation != null ? a.undoWhatIf : null,
    const KeyCombo(LogicalKeyboardKey.escape): a.preview != null
        ? a.closePreview
        : a.variation != null
        ? a.backToGame
        : back,
  };
}

AnalysisController watchAnalysis(BuildContext context) {
  context.dependOnInheritedWidgetOfExactType<_Watch>();
  return Services.of(context).analysis;
}

class AnalyzeScreen extends StatefulWidget {
  const AnalyzeScreen({super.key, this.onBack});

  /// Set when this is opened as its own page, to leave it.
  final VoidCallback? onBack;

  @override
  State<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends State<AnalyzeScreen> {
  Listenable? _changes;

  void _back(Services s) =>
      widget.onBack != null ? widget.onBack!() : s.go(s.analysisFrom.value!);

  /// "Back to Train" and so on, after opening a game from another section.
  Widget _backBar(Services s) => ValueListenableBuilder(
    valueListenable: s.analysisFrom,
    builder: (context, from, _) {
      if (from == null && widget.onBack == null) return const SizedBox.shrink();
      const names = {
        trainingTab: 'Train',
        gamesTab: 'Games',
        insightsTab: 'Insights',
        settingsTab: 'Settings',
        libraryTab: 'Library',
        boardTab: 'Board',
        todayTab: 'Today',
      };
      final to = widget.onBack != null
          ? 'the player database'
          : names[from] ?? 'where you were';
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, Space.xs, 0, 0),
          child: Tooltip(
            message: 'Esc',
            child: TextButton.icon(
              onPressed: () => _back(s),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text('Back to $to'),
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    _changes ??= Listenable.merge([
      s.analysis,
      s.settings,
      s.engine,
      s.browser,
      ?s.profiles,
    ]);
    return Hotkeys(
      bindings: () => _analysisKeys(
        s.analysis,
        back: s.analysisFrom.value != null || widget.onBack != null
            ? () => _back(s)
            : null,
      ),
      child: _Watch(
        notifier: _changes,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _backBar(s),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      // By window width: the navigation rail takes part of it.
                      if (MediaQuery.sizeOf(context).width >= desktopWidth) {
                        return _DesktopLayout(width: c.maxWidth);
                      }
                      final wide = c.maxWidth > 700 && c.maxWidth > c.maxHeight;
                      if (wide) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Center(
                                  child: _BoardArea(
                                    maxHeight: c.maxHeight - 24,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              const SizedBox(
                                width: 380,
                                child: _Panel(wide: true),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                            child: _BoardArea(maxHeight: c.maxHeight * 0.6),
                          ),
                          const Expanded(child: _Panel(wide: false)),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> addToRevisit(
  BuildContext context,
  String fen, {
  String? gameId,
  int? ply,
}) async {
  final c = TextEditingController();
  final note = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Revisit later'),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Note (optional)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (note == null || !context.mounted) return;
  await Services.of(context).store.addPosition(
    SavedPosition(
      id: newId(),
      fen: fen,
      note: note.trim(),
      addedAt: DateTime.now(),
      gameId: gameId,
      ply: ply,
    ),
  );
  if (context.mounted) snack(context, 'Added to positions to revisit');
}

class _BoardArea extends StatelessWidget {
  const _BoardArea({required this.maxHeight, this.players = true});
  final double maxHeight;

  /// The player bars above and below the board. A puzzle has none.
  final bool players;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final a = watchAnalysis(context);
    return LayoutBuilder(
      builder: (context, c) {
        const barW = 24.0, gap = 4.0;
        final tab = players ? _PlayerTab.heightFor(context) : 0.0;
        final double fit = math.max(
          160.0,
          math.min(
            c.maxWidth.isFinite ? c.maxWidth - barW - gap : 600.0,
            maxHeight - 2 * tab,
          ),
        );
        // Same whole-pixel size the board snaps to, so the shadow and player
        // tabs line up with it exactly.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final size = (fit * dpr / 8).floor() * 8 / dpr;
        final pos = a.shownPosition;
        final last = a.preview != null
            ? a.previewUcis![a.previewIndex]
            : (a.ply > 0 ? a.line.plies[a.ply - 1].uci : null);
        final lastMove = last == null
            ? null
            : (
                Square.fromName(last.substring(0, 2)),
                Square.fromName(last.substring(2, 4)),
              );

        final arrows = <BoardArrow>[];
        if (a.preview == null && s.settings.arrows != ArrowMode.off) {
          final lines = a.liveHere?.lines ?? const [];
          final firsts = lines.isNotEmpty
              ? [for (final l in lines) l.pv.firstOrNull]
              : [a.reviewHere?.bestMove];
          final shown = s.settings.arrows == ArrowMode.all
              ? firsts
              : firsts.take(1);
          for (final (i, u) in shown.indexed) {
            if (u == null || !RegExp(r'^[a-h][1-8][a-h][1-8]').hasMatch(u)) {
              continue;
            }
            arrows.add(
              BoardArrow(
                Square.fromName(u.substring(0, 2)),
                Square.fromName(u.substring(2, 4)),
                BoardColors.arrow.withValues(alpha: i == 0 ? 0.85 : 0.45),
              ),
            );
          }
        }
        final threat = a.preview == null ? a.threat : null;
        if (threat != null) {
          arrows.add(
            BoardArrow(
              threat.move.from,
              threat.move.to,
              const Color(0xD9E5403A),
            ),
          );
        }
        final mr = a.preview == null && !s.settings.hideClassifications
            ? a.lastMoveReview
            : null;
        final badge = mr != null && lastMove != null
            ? (lastMove.$2, ClassBadge(mr.cls, size: 22))
            : null;

        return SizedBox(
          width: size + barW + gap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (players)
                _PlayerTab(side: a.orientation.opposite, height: tab),
              Row(
                children: [
                  SizedBox(
                    height: size,
                    child: EvalBar(
                      eval: a.currentEval,
                      orientation: a.orientation,
                      width: barW,
                    ),
                  ),
                  const SizedBox(width: gap),
                  _WheelStep(
                    onStep: (d) => a.goTo(a.ply + d),
                    child: SizedBox(
                      width: size,
                      child: ChessBoard(
                        position: pos,
                        orientation: a.orientation,
                        lastMove: lastMove,
                        arrows: arrows,
                        badge: badge,
                        showCoordinates: s.settings.showCoordinates,
                        shapes: a.shapes,
                        onShape: a.toggleShape,
                        onClearShapes: a.clearShapes,
                        onBlocked: s.settings.moveHints
                            ? (why) => snack(
                                context,
                                '$why. Press ← to step back and play the other side.',
                              )
                            : null,
                        // What-if moves never touch the game, so they are
                        // fine during a review; free-play edits are not.
                        onMove: a.preview != null || (a.reviewing && a.freePlay)
                            ? null
                            : a.userMove,
                      ),
                    ),
                  ),
                ],
              ),
              if (players) _PlayerTab(side: a.orientation, height: tab),
            ],
          ),
        );
      },
    );
  }
}

/// Player card above/below the board: profile picture, title, name, rating,
/// captured material and whose turn it is.
class _PlayerTab extends StatelessWidget {
  const _PlayerTab({required this.side, required this.height});
  final Side side;
  final double height;

  static const _picture = 38.0;

  /// Rounded up, as the height of a line of text is.
  static double _scaled(BuildContext context, double size) =>
      MediaQuery.textScalerOf(context).scale(size).ceilToDouble();

  /// The captured pieces' row grows with the text, for the points beside them.
  static double _capturedHeight(BuildContext context) =>
      math.max(17, _scaled(context, 17));

  /// Room for the name above the captured pieces, whatever the text size.
  static double heightFor(BuildContext context) =>
      8 + math.max(_picture, _scaled(context, 21) + _capturedHeight(context));

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final a = watchAnalysis(context);
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final colour = side == Side.white ? 'White' : 'Black';
    final h = a.game.headers[colour];
    final name = (h == null || h == '?') ? colour : h;
    final elo = a.game.headers['${colour}Elo'];
    final edge = materialEdge(a.shownPosition.board, side);
    final toMove = a.shownPosition.turn == side && !a.shownPosition.isGameOver;
    final me = GameStore.detectColor(a.game, s.settings.myNames) == side;
    // Only names from a Chess.com or Lichess game are looked up; each side
    // is resolved by its own username, so pictures cannot swap.
    final site = h == null || h == '?' ? null : gameSite(a.game.headers);
    if (site != null) s.profiles?.request(site, name);
    final profile = site == null ? null : s.profiles?.lookup(site, name);
    final title = profile?.title ?? a.game.headers['${colour}Title'];
    final details = [
      ?profile?.name,
      for (final r in (profile?.ratings ?? const <String, int>{}).entries)
        '${r.key} ${r.value}',
    ];
    final muted = theme.textTheme.labelMedium?.copyWith(color: p.muted);
    final card = Row(
      children: [
        PlayerAvatar(
          image: s.profiles?.avatarOf(profile),
          size: _picture,
          highlight: me,
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (title != null && title != '-' && title != '?') ...[
                    _Title(title),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (elo != null && elo != '?') ...[
                    const SizedBox(width: 6),
                    Text('($elo)', style: muted),
                  ],
                  if (profile?.name case final real?) ...[
                    const SizedBox(width: Space.sm),
                    Flexible(
                      child: Text(
                        real,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ),
                  ],
                ],
              ),
              SizedBox(
                height: _capturedHeight(context),
                child: Row(
                  children: [
                    for (final e in edge.extra.entries)
                      for (var i = 0; i < e.value; i++)
                        CapturedPiece(
                          Piece(color: side.opposite, role: e.key),
                          tint: p.muted,
                        ),
                    if (edge.points > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.xs),
                        child: Text('+${edge.points}', style: muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (toMove)
          Tooltip(
            message: 'To move',
            child: Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: Space.xs),
              decoration: BoxDecoration(color: p.text, shape: BoxShape.circle),
            ),
          ),
      ],
    );
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: details.isEmpty
            ? card
            : Tooltip(message: details.join('\n'), child: card),
      ),
    );
  }
}

/// A chess title badge such as GM.
class _Title extends StatelessWidget {
  const _Title(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.error,
      borderRadius: BorderRadius.circular(controlRadius),
    ),
    child: Text(
      title,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.onError,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Panel extends StatefulWidget {
  const _Panel({required this.wide});
  final bool wide;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  final _currentKey = GlobalKey();
  final _feedbackKey = GlobalKey();
  final _scroll = ScrollController();
  int _lastPly = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final p = PlyPalette.of(context);
    if (a.ply != _lastPly) {
      _lastPly = a.ply;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Keep the rating of the shown move in view while stepping.
        final ctx = _feedbackKey.currentContext;
        if (a.ply == 0 && _scroll.hasClients) {
          // Back at the start: show the header and load box again.
          _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
          );
        } else if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 150),
            alignment: 0.0,
          );
        }
      });
    }
    final content = Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(8),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                decoration: p.cardBox(),
                child: crowded(context)
                    ? const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [_GameTitle(), _IconRow()],
                      )
                    : const Row(
                        children: [
                          Expanded(child: _GameTitle()),
                          _IconRow(),
                        ],
                      ),
              ),
              const SizedBox(height: 8),
              const LoadCard(),
              const SizedBox(height: 8),
              const _AnalyseButton(),
              const SizedBox(height: 8),
              KeyedSubtree(key: _feedbackKey, child: const _MoveFeedback()),
              const SizedBox(height: 8),
              const _EnginePanel(),
              const SizedBox(height: 8),
              _MoveList(currentKey: _currentKey),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  'Game review',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: _GameReview(),
              ),
            ],
          ),
        ),
        const _Controls(),
      ],
    );
    if (!widget.wide) return content;
    return Container(
      decoration: p.panelBox(),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}

/// Saves the current game to local history, offering to turn history on
/// first when the player has turned it off.
Future<void> saveToGames(BuildContext context) async {
  final s = Services.of(context);
  if (!s.settings.saveHistory) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turn on local history?'),
        content: const Text(
          'Local history is off, so games and analysis are kept only until '
          'kiv closes. Turning it on saves reviewed games on this PC (never '
          'online). You can turn it off or delete the data in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Turn on and save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await s.settings.update((x) => x.saveHistory = true);
  }
  await s.analysis.save();
  if (context.mounted) snack(context, 'Saved to Games');
}

/// The narrow layout's controls, next to the game title.
class _IconRow extends StatelessWidget {
  const _IconRow();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Flip board (F)',
          onPressed: a.flip,
          icon: const Icon(Icons.swap_vert),
        ),
        const _EngineToggle(),
        IconButton(
          tooltip: 'Analysis settings',
          onPressed: () => showAnalysisSettings(context),
          icon: const Icon(Icons.settings_outlined),
        ),
        IconButton(
          tooltip: 'Share game',
          onPressed: () => showShareGame(context),
          icon: const Icon(Icons.share_outlined),
        ),
        IconButton(
          tooltip: a.savedId == null ? 'Save to Games' : 'Save changes',
          onPressed: () => saveToGames(context),
          icon: Badge(
            isLabelVisible: a.dirty && a.savedId != null,
            smallSize: 7,
            child: Icon(
              a.savedId == null ? Icons.bookmark_add_outlined : Icons.bookmark,
            ),
          ),
        ),
        _MoreMenu(a: a),
      ],
    );
  }
}

class _EngineToggle extends StatelessWidget {
  const _EngineToggle();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final p = PlyPalette.of(context);
    return IconButton(
      tooltip: a.reviewing
          ? 'Live engine: available when the analysis is done'
          : 'Live engine (E)',
      isSelected: a.engineOn,
      style: IconButton.styleFrom(
        backgroundColor: a.engineOn ? p.raised : null,
      ),
      onPressed: a.reviewing ? null : a.toggleEngine,
      icon: const Icon(Icons.memory_outlined),
      selectedIcon: const Icon(Icons.memory),
    );
  }
}

/// [full] adds what the narrow layout already shows as icons.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.a, this.full = false});
  final AnalysisController a;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final r = a.review;
    final deep = a.settings.deepReviewDepth;
    final deeper = full && !a.reviewing && r != null && r.complete;
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: Badge(
        isLabelVisible: full && a.dirty && a.savedId != null,
        smallSize: 7,
        child: const Icon(Icons.more_vert),
      ),
      onSelected: (v) async {
        switch (v) {
          case 'deeper':
            a.startReview(depth: deep);
          case 'threat':
            a.toggleThreat();
          case 'share':
            showShareGame(context);
          case 'save':
            await saveToGames(context);
          case 'settings':
            showAnalysisSettings(context);
          case 'details':
            // Save unsaved moves first so editing details cannot discard them.
            final saved = a.dirty || a.saved == null
                ? await a.save()
                : a.saved!;
            if (!context.mounted) return;
            await editGameDetails(context, saved);
          case 'copy':
            await a.save(asNew: true);
            if (context.mounted) snack(context, 'Saved as a new game');
          case 'revisit':
            await addToRevisit(
              context,
              a.position.fen,
              gameId: a.savedId,
              ply: a.ply,
            );
          case 'file':
            await pickPgnFile(context);
          case 'new':
            a.newGame();
        }
      },
      itemBuilder: (_) => [
        if (deeper)
          PopupMenuItem(
            value: 'deeper',
            enabled: r.depth < deep,
            child: Text(
              r.depth < deep
                  ? 'Deeper review (depth $deep, slower)'
                  : 'Analysed at depth ${r.depth}',
            ),
          ),
        if (a.threat != null || a.canShowThreat)
          PopupMenuItem(
            value: 'threat',
            child: Text(
              a.threat != null ? 'Hide threat (T)' : 'Show threat (T)',
            ),
          ),
        if (full) ...[
          const PopupMenuItem(
            value: 'share',
            child: Text('Share / export PGN'),
          ),
          PopupMenuItem(
            value: 'save',
            child: Text(a.savedId == null ? 'Save to Games' : 'Save changes'),
          ),
          const PopupMenuItem(
            value: 'settings',
            child: Text('Analysis settings'),
          ),
          const PopupMenuDivider(),
        ],
        const PopupMenuItem(value: 'file', child: Text('Open PGN file')),
        // These write to local history, so they only appear when it is on.
        if (a.settings.saveHistory) ...const [
          PopupMenuItem(value: 'details', child: Text('Edit game details')),
          PopupMenuItem(value: 'copy', child: Text('Save as new game')),
          PopupMenuItem(
            value: 'revisit',
            child: Text('Revisit this position later'),
          ),
        ],
        const PopupMenuItem(value: 'new', child: Text('New game')),
      ],
    );
  }
}

/// The main action: analyse the game; then its progress and status.
class _AnalyseButton extends StatelessWidget {
  const _AnalyseButton();

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final a = watchAnalysis(context);
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final r = a.review;
    if (a.reviewing) {
      final done = r?.analysedCount ?? 0, total = a.game.length + 1;
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: p.cardBox(accent: theme.colorScheme.primary),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Analysing the game · $done of $total positions',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: done / total),
                  const SizedBox(height: 4),
                  Text('Depth ${a.reviewingDepth}', style: muted),
                ],
              ),
            ),
            TextButton(onPressed: a.cancelReview, child: const Text('Stop')),
          ],
        ),
      );
    }
    if (r == null || r.analysedCount == 0) {
      final none = a.game.length == 0;
      return Tooltip(
        message: none
            ? 'Open a game first'
            : 'Stockfish checks every position at depth '
                  '${s.settings.reviewDepth} and rates each move',
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            textStyle: theme.textTheme.titleSmall,
          ),
          onPressed: none ? null : a.startReview,
          icon: const Icon(Icons.query_stats),
          label: const Text('Analyse game'),
        ),
      );
    }
    // A finished analysis needs no button; the review section says so.
    if (r.complete) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: p.cardBox(),
      child: Row(
        children: [
          Icon(Icons.timelapse, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Partial analysis · ${r.analysedCount} of '
              '${r.positions.length} positions',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(onPressed: a.startReview, child: const Text('Resume')),
        ],
      ),
    );
  }
}

/// The live engine: nothing while it is off, else one row per line.
class _EnginePanel extends StatelessWidget {
  const _EnginePanel();

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final pos = a.position;
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final error = a.engineOn ? null : a.engineError;
    final threat = a.threat != null || a.findingThreat;
    if (!a.engineOn && error == null && !threat) {
      return const SizedBox.shrink();
    }

    Widget bar(List<Widget> children) => Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.xs,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );

    if (pos.isGameOver) {
      final text = pos.isCheckmate
          ? 'Checkmate · ${pos.turn == Side.white ? 'Black' : 'White'} wins'
          : pos.isStalemate
          ? 'Stalemate · draw'
          : 'Insufficient material · draw';
      return bar([Text(text, style: theme.textTheme.bodyMedium)]);
    }
    if (error != null) {
      return bar([
        Text(
          'Engine unavailable: $error',
          style: muted?.copyWith(color: theme.colorScheme.error),
        ),
      ]);
    }

    final r = a.liveHere;
    final starting = s.engine.status == EngineStatus.starting;
    final limit = s.settings.timeLimitOn
        ? '${s.settings.timeLimitSec}s'
        : '${s.settings.liveDepth}';
    final depth = !a.engineOn
        ? 'Live engine off'
        : r == null
        ? (starting ? 'Starting engine…' : 'Thinking…')
        : r.complete
        ? 'depth ${r.depth}'
        : r.finished
        ? 'depth ${r.depth} · stopped (partial)'
        : 'depth ${r.depth}/$limit';
    return bar([
      Row(
        children: [
          Tooltip(
            message: s.engine.engineName ?? 'Stockfish',
            child: Text(depth, style: muted),
          ),
          if (a.engineOn && (r == null || !r.finished))
            const Padding(
              padding: EdgeInsets.only(left: Space.sm),
              child: SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
          const Spacer(),
          Tooltip(
            message: 'What the opponent wants to do next (T)',
            child: TextButton.icon(
              onPressed: a.threat != null || a.canShowThreat
                  ? a.toggleThreat
                  : null,
              icon: const Icon(Icons.warning_amber_rounded, size: 16),
              label: Text(
                a.findingThreat
                    ? 'Looking…'
                    : a.threat != null
                    ? 'Threat: ${a.threat!.san}'
                    : 'Threat',
              ),
            ),
          ),
        ],
      ),
      if (a.engineOn && r != null)
        for (final line in r.lines)
          _PvLine(
            eval: line.eval.label,
            pv: line.pv,
            from: pos,
            simple: s.settings.simpleNotation,
          ),
    ]);
  }
}

/// One engine line: its evaluation, then as many moves as fit on the row.
class _PvLine extends StatelessWidget {
  const _PvLine({
    required this.eval,
    required this.pv,
    required this.from,
    required this.simple,
  });
  final String eval;
  final List<String> pv;
  final Position from;
  final bool simple;

  static const _height = 22.0;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final sans = uciLineToSan(from, pv, max: 12);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    var n = from.fullmoves;
    var white = from.turn == Side.white;
    final items = <Widget>[];
    for (var i = 0; i < sans.length; i++) {
      final prefix = white ? '$n. ' : (i == 0 ? '$n… ' : '');
      if (!white) n++;
      white = !white;
      items.add(
        SizedBox(
          height: _height,
          child: InkWell(
            borderRadius: BorderRadius.circular(controlRadius),
            onTap: () => a.previewLine(pv, i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              child: MoveText(
                sans[i],
                simple: simple,
                prefix: prefix,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: _height,
      child: Row(
        children: [
          Tooltip(
            message: '+ favours White, − favours Black',
            child: Container(
              width: 48,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 1),
              decoration: BoxDecoration(
                color: p.raised,
                borderRadius: BorderRadius.circular(controlRadius),
              ),
              child: Text(eval, style: theme.textTheme.labelMedium),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(clipBehavior: Clip.hardEdge, children: items),
          ),
        ],
      ),
    );
  }
}

class _PreviewBanner extends StatelessWidget {
  const _PreviewBanner();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final sans = a.previewSans!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.xs,
        Space.sm,
        Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Engine line · ${a.previewIndex + 1}/${sans.length}',
                  style: theme.textTheme.labelLarge,
                ),
              ),
              IconButton(
                tooltip: 'Previous',
                onPressed: () => a.previewStep(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: 'Next',
                onPressed: () => a.previewStep(1),
                icon: const Icon(Icons.chevron_right),
              ),
              TextButton(onPressed: a.playPreview, child: const Text('Play')),
              IconButton(
                tooltip: 'Close',
                onPressed: a.closePreview,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Wrap(
            children: [
              for (var i = 0; i < sans.length; i++)
                InkWell(
                  onTap: () => a.previewStep(i - a.previewIndex),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: i == a.previewIndex
                        ? BoxDecoration(
                            color: p.raised,
                            borderRadius: BorderRadius.circular(controlRadius),
                          )
                        : null,
                    child: MoveText(
                      sans[i],
                      simple: a.settings.simpleNotation,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The game's moves as a two-column table (White, Black). The shown move is
/// highlighted; rated moves carry a small symbol, coloured for errors and
/// standout moves, with the rating as tooltip. Clicking a move shows it.
class _MoveList extends StatelessWidget {
  const _MoveList({required this.currentKey});
  final GlobalKey currentKey;

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final g = a.game;
    if (g.length == 0) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          'No moves yet. Open a game, or play moves on the board.',
          style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
        ),
      );
    }
    final hide = a.settings.hideClassifications;
    // On a what-if line the game's move it branched from stays marked.
    final shown = a.onWhatIf ? a.branch : a.ply;

    Widget cell(int i) {
      final mr = hide || i >= a.moveReviews.length ? null : a.moveReviews[i];
      final current = shown == i + 1;
      final notable =
          mr != null &&
          (mr.cls.isError ||
              mr.cls == MoveClass.brilliant ||
              mr.cls == MoveClass.critical);
      final text = MoveText(
        g.plies[i].san,
        simple: a.settings.simpleNotation,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: current ? FontWeight.w700 : null,
        ),
      );
      final row = Row(
        children: [
          Flexible(child: text),
          if (notable) ...[
            const SizedBox(width: 4),
            Text(
              classSymbol(mr.cls),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: classInk(context, mr.cls),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      );
      final box = Container(
        key: current && !a.onWhatIf ? currentKey : null,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: current
            ? BoxDecoration(
                color: theme.colorScheme.primary.withValues(
                  alpha: a.onWhatIf ? 0.10 : 0.24,
                ),
                borderRadius: BorderRadius.circular(controlRadius),
                border: a.onWhatIf
                    ? Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.6),
                      )
                    : null,
              )
            : null,
        child: row,
      );
      return Semantics(
        button: true,
        selected: current,
        label: mr?.cls.label,
        child: Tooltip(
          message: mr == null ? '' : mr.cls.label,
          child: InkWell(
            borderRadius: BorderRadius.circular(panelRadius),
            onTap: () => a.goToGame(i + 1),
            child: box,
          ),
        ),
      );
    }

    final rows = <Widget>[];
    // A game from a position with Black to move starts with "1… e5".
    final offset = g.initial.turn == Side.black ? 1 : 0;
    if (a.variation != null && a.branch == 0) {
      rows.add(_WhatIfBlock(currentKey: currentKey));
    }
    for (var r = 0; r * 2 - offset < g.length; r++) {
      final w = r * 2 - offset, b = w + 1;
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  '${g.initial.fullmoves + r}.',
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(child: w >= 0 ? cell(w) : const SizedBox()),
              const SizedBox(width: 4),
              Expanded(child: b < g.length ? cell(b) : const SizedBox()),
            ],
          ),
        ),
      );
      if (a.variation != null &&
          a.branch > 0 &&
          (a.branch - 1 == w || a.branch - 1 == b)) {
        rows.add(_WhatIfBlock(currentKey: currentKey));
      }
    }
    final result = g.result;
    if (result != '*') {
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(42, 6, 0, 2),
          child: Text(result, style: theme.textTheme.bodyMedium),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    final a = watchAnalysis(context);
    final back = a.ply > 0, forward = a.ply < a.line.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            tooltip: 'First move (Home)',
            onPressed: back ? () => a.goTo(0) : null,
            icon: const Icon(Icons.first_page, size: 24),
          ),
          IconButton(
            tooltip: 'Previous move (←)',
            onPressed: back ? () => a.goTo(a.ply - 1) : null,
            icon: const Icon(Icons.chevron_left, size: 24),
          ),
          IconButton(
            tooltip: a.autoplaying ? 'Pause (P)' : 'Play (P)',
            onPressed: a.line.length == 0 ? null : a.toggleAutoplay,
            icon: Icon(
              a.autoplaying ? Icons.pause : Icons.play_arrow,
              size: 24,
            ),
          ),
          IconButton(
            tooltip: 'Next move (→)',
            onPressed: forward ? () => a.goTo(a.ply + 1) : null,
            icon: const Icon(Icons.chevron_right, size: 24),
          ),
          IconButton(
            tooltip: 'Last move (End)',
            onPressed: forward ? () => a.goTo(a.line.length) : null,
            icon: const Icon(Icons.last_page, size: 24),
          ),
        ],
      ),
    );
  }
}
