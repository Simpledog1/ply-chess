import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../audio/sounds.dart';
import '../../chess/move_speed.dart';
import '../../library/lessons.dart';
import '../../library/study.dart';
import '../../training/move_explainer.dart';
import '../../training/puzzle.dart';
import '../../training/puzzle_solver.dart';
import '../../training/refutation.dart';
import '../../training/training_controller.dart' show MoveFeedback;
import '../../training/weakness_themes.dart';
import '../board/chess_board.dart';
import '../board/feedback_board.dart';
import '../import_export.dart' show snack;
import '../services.dart';
import '../training/training_screen.dart' show trainThemes;
import '../../theme/ply_theme.dart';

part 'lesson_reader.dart';
part 'study_reader.dart';

/// The Chess Library: lesson cards, and your own annotated PGN studies.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryLesson? _lesson;
  List<Study>? _studies;
  ValueNotifier<String?>? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final page = Services.of(context).libraryPage;
    if (page == _page) return;
    _page?.removeListener(_closeReaders);
    _page = page..addListener(_closeReaders);
  }

  @override
  void dispose() {
    _page?.removeListener(_closeReaders);
    super.dispose();
  }

  /// Choosing a page leaves whatever lesson or study was open.
  void _closeReaders() => setState(() {
    _lesson = null;
    _studies = null;
  });

  Future<void> _openStudy() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: 'Open a PGN study');
      if (files.isEmpty || !mounted) return;
      final bytes = await files.first.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) snack(context, 'File is too large (over 5 MB)');
        return;
      }
      final studies = parseStudies(utf8.decode(bytes, allowMalformed: true));
      if (mounted) setState(() => _studies = studies);
    } on FormatException catch (e) {
      if (mounted) snack(context, e.message);
    } catch (e) {
      if (mounted) snack(context, 'Could not read file: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.settings,
        s.training,
        s.learning,
        s.libraryPage,
      ]),
      builder: (context, _) {
        final lesson = _lesson;
        if (lesson != null) {
          return _LessonReader(
            key: ValueKey(lesson.id),
            lesson: lesson,
            examples: libraryExamples(s.training.catalogue.all)[lesson.id]!,
            onClose: () => setState(() => _lesson = null),
          );
        }
        final studies = _studies;
        if (studies != null) {
          return _StudyReader(
            studies: studies,
            onClose: () => setState(() => _studies = null),
          );
        }
        return _Shelf(
          onLesson: (l) => setState(() => _lesson = l),
          onStudy: _openStudy,
        );
      },
    );
  }
}

/// The piece drawn beside a lesson in the list: the one the idea is usually
/// about. Lessons not named here take their shelf's piece.
const _lessonPieces = {
  'fork': Role.knight,
  'pin': Role.bishop,
  'skewer': Role.rook,
  'hanging': Role.queen,
  'trapped': Role.bishop,
  'discheck': Role.rook,
  'xray': Role.rook,
  'mate1': Role.queen,
  'mate2': Role.queen,
  'mate3': Role.queen,
  'backrank': Role.rook,
  'smothered': Role.knight,
  'anastasia': Role.knight,
  'arabian': Role.rook,
  'boden': Role.bishop,
  'opera': Role.rook,
  'hook': Role.rook,
  'promotion': Role.pawn,
  'underpromotion': Role.knight,
  'enpassant': Role.pawn,
  'advancedpawn': Role.pawn,
  'exposedking': Role.king,
};

const _shelfPieces = {
  'Core tactics': Role.queen,
  'Discoveries and lines': Role.bishop,
  'Pulling pieces': Role.rook,
  'Timing and quiet play': Role.knight,
  'Checkmate patterns': Role.king,
  'Pawns, kings and defence': Role.pawn,
};

/// Below this width there is no room for the preview: a tap opens the lesson.
const _previewWidth = 760.0;

/// The lessons as a list, grouped by shelf, beside one preview of the chosen
/// lesson's idea.
class _Shelf extends StatefulWidget {
  const _Shelf({required this.onLesson, required this.onStudy});
  final ValueChanged<LibraryLesson> onLesson;
  final VoidCallback onStudy;

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  String? _selected;
  DemoPlayer? _player;

  /// Preview positions already looked up, for a catalogue of [_size] puzzles.
  final _previews = <String, Puzzle?>{};
  int _size = -1;

  @override
  void dispose() {
    _player?.cancel();
    super.dispose();
  }

  void _stop() {
    _player?.cancel();
    _player = null;
  }

  void _choose(LibraryLesson lesson, {required bool preview}) {
    if (!preview || _selected == lesson.id) return widget.onLesson(lesson);
    setState(() {
      _stop();
      _selected = lesson.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    if (!s.training.catalogue.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final catalogue = s.training.catalogue;
    if (_size != catalogue.size) {
      _size = catalogue.size;
      _previews.clear();
    }
    final examples = libraryExamples(catalogue.all);
    final page = s.libraryPage.value;
    final shelves = page == null ? libraryShelves : [page];
    final shown = [for (final sh in shelves) ...lessonsOnShelf(sh)];
    // The chosen lesson, or the first one on this page.
    final chosen =
        shown.where((l) => l.id == _selected).firstOrNull ?? shown.first;
    _selected = chosen.id;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= _previewWidth;
                final list = _list(context, shelves, examples, wide);
                if (!wide) return list;
                final practice = {
                  for (final e in examples.values) ...e.map((p) => p.id),
                };
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: list),
                    Expanded(
                      flex: 5,
                      child: _Preview(
                        key: const Key('lesson-preview'),
                        lesson: chosen,
                        puzzle: _previews.putIfAbsent(
                          chosen.id,
                          () => lessonPreview(chosen, catalogue.all, practice),
                        ),
                        player: _player,
                        onPlay: (demo) => setState(() {
                          _stop();
                          _player = DemoPlayer(
                            demo,
                            sound: (x) => unawaited(s.sound?.play(x)),
                            instant: MediaQuery.disableAnimationsOf(context),
                          )..play();
                        }),
                        onStop: () => setState(_stop),
                        onOpen: () => widget.onLesson(chosen),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<String> shelves,
    Map<String, List<Puzzle>> examples,
    bool wide,
  ) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final page = s.libraryPage.value;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      // One row for the title, then one per shelf.
      itemCount: shelves.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chess Library',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                page == null
                    ? '${libraryLessons.length} lessons on '
                          '${libraryShelves.length} shelves'
                    : '${lessonsOnShelf(page).length} lessons on this shelf',
                style: muted,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: widget.onStudy,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Open a PGN study'),
              ),
              // Desktop picks the page from the rail; narrow windows have no
              // hover.
              if (MediaQuery.sizeOf(context).width < desktopWidth)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final String? sh in [null, ...libraryShelves])
                        ChoiceChip(
                          label: Text(sh ?? 'All lessons'),
                          selected: page == sh,
                          onSelected: (_) => s.libraryPage.value = sh,
                        ),
                    ],
                  ),
                ),
            ],
          );
        }
        final shelf = shelves[i - 1];
        return Padding(
          key: Key('shelf-$shelf'),
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(shelf, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              for (final l in lessonsOnShelf(shelf))
                _LessonRow(
                  key: Key('lesson-${l.id}'),
                  lesson: l,
                  examples: examples[l.id]!,
                  done: s.learning.solvedIds,
                  selected: wide && l.id == _selected,
                  onTap: () => _choose(l, preview: wide),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One lesson in the list: its piece, name, idea, level and progress.
class _LessonRow extends StatelessWidget {
  const _LessonRow({
    super.key,
    required this.lesson,
    required this.examples,
    required this.done,
    required this.selected,
    required this.onTap,
  });
  final LibraryLesson lesson;
  final List<Puzzle> examples;
  final Set<String> done;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final solved = examples.where((e) => done.contains(e.id)).length;
    final complete = examples.isNotEmpty && solved == examples.length;
    final role =
        _lessonPieces[lesson.id] ?? _shelfPieces[lesson.shelf] ?? Role.pawn;
    return Material(
      color: selected ? p.raised : Colors.transparent,
      borderRadius: BorderRadius.circular(panelRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(panelRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              PieceImage(Piece(color: Side.white, role: role), size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lesson.title, style: theme.textTheme.titleSmall),
                    Text(lesson.summary, style: muted),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (complete) ...[
                        const Icon(
                          Icons.check_circle,
                          size: 16,
                          color: feedbackGreen,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        '$solved of ${examples.length} solved',
                        style: muted,
                      ),
                    ],
                  ),
                  Text(lesson.level, style: muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chosen lesson's idea on a large board, with the key move drawn.
class _Preview extends StatelessWidget {
  const _Preview({
    super.key,
    required this.lesson,
    required this.puzzle,
    required this.player,
    required this.onPlay,
    required this.onStop,
    required this.onOpen,
  });
  final LibraryLesson lesson;
  final Puzzle? puzzle;
  final DemoPlayer? player;
  final ValueChanged<Demo> onPlay;
  final VoidCallback onStop;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final shown = puzzle == null ? null : PuzzleSolver(puzzle!);
    final line = shown == null
        ? const <Move>[]
        : parseLine(shown.position, puzzle!.moves.skip(1));
    final key = line.firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
      child: LayoutBuilder(
        builder: (context, c) {
          final side = math.max(160.0, math.min(c.maxWidth, c.maxHeight - 190));
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (shown != null) ...[
                  SizedBox.square(
                    dimension: side,
                    child: FeedbackBoard(
                      position: shown.position,
                      orientation: shown.solver,
                      showCoordinates: false,
                      arrow: key is NormalMove ? (key.from, key.to) : null,
                      demo: player,
                      onDemoCancel: onStop,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${shown.solver == Side.white ? 'White' : 'Black'} to '
                    'move. The arrow shows the idea.',
                    style: muted,
                  ),
                ],
                const SizedBox(height: 10),
                Text(lesson.title, style: theme.textTheme.titleLarge),
                Text('${lesson.level} · ${lesson.summary}', style: muted),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(Icons.menu_book_outlined, size: 18),
                      label: const Text('Open lesson'),
                    ),
                    if (shown != null && line.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => onPlay(
                          Demo(
                            shown.position,
                            line,
                            explainBest(shown.position, line),
                            good: true,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: const Text('Play the idea'),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Board on the left, reading on the right (stacked when narrow).
class _ReaderLayout extends StatelessWidget {
  const _ReaderLayout({required this.board, required this.page});
  final Widget board;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 860;
            final reading = Container(
              width: wide ? 420 : null,
              decoration: p.panelBox(),
              clipBehavior: Clip.antiAlias,
              child: Material(color: Colors.transparent, child: page),
            );
            final square = LayoutBuilder(
              builder: (context, b) => Center(
                child: SizedBox.square(
                  dimension: math.min(b.maxWidth, b.maxHeight),
                  child: board,
                ),
              ),
            );
            return Padding(
              padding: const EdgeInsets.all(12),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: square),
                        const SizedBox(width: 16),
                        reading,
                      ],
                    )
                  : Column(
                      children: [
                        SizedBox(height: c.maxHeight * 0.5, child: square),
                        const SizedBox(height: 8),
                        Expanded(child: reading),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }
}

(Square, Square)? _squares(String? uci) => uci == null
    ? null
    : (
        Square.fromName(uci.substring(0, 2)),
        Square.fromName(uci.substring(2, 4)),
      );
