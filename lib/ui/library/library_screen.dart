import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../audio/sounds.dart';
import '../../library/lessons.dart';
import '../../library/study.dart';
import '../../training/puzzle.dart';
import '../../training/puzzle_solver.dart';
import '../../training/refutation.dart';
import '../../training/training_controller.dart' show MoveFeedback;
import '../board/chess_board.dart';
import '../board/feedback_board.dart';
import '../import_export.dart' show snack;
import '../services.dart';
import '../../theme/ply_data_viz.dart' show chartColor;
import '../../theme/ply_theme.dart';

part 'lesson_reader.dart';
part 'study_reader.dart';

/// Asks for a PGN study and opens it as its own page.
Future<void> openPgnStudy(BuildContext context) async {
  try {
    final files = await FilePicker.pickFiles(dialogTitle: 'Open a PGN study');
    if (files.isEmpty || !context.mounted) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      if (context.mounted) snack(context, 'File is too large (over 5 MB)');
      return;
    }
    final studies = parseStudies(utf8.decode(bytes, allowMalformed: true));
    if (context.mounted) await showStudies(context, studies);
  } on FormatException catch (e) {
    if (context.mounted) snack(context, e.message);
  } catch (e) {
    if (context.mounted) snack(context, 'Could not read file: $e');
  }
}

Future<void> showStudies(BuildContext context, List<Study> studies) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (page) => _StudyReader(
          studies: studies,
          onClose: () => Navigator.pop(page),
        ),
      ),
    );

/// The Library: lesson cards.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryLesson? _lesson;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.settings, s.training]),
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
        return _Shelf(onLesson: (l) => setState(() => _lesson = l));
      },
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({required this.onLesson});
  final ValueChanged<LibraryLesson> onLesson;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    if (!s.training.catalogue.loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final examples = libraryExamples(s.training.catalogue.all);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text(
                  'Library',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text('Short lessons with positions to solve', style: muted),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    for (final l in libraryLessons)
                      _LessonCard(
                        lesson: l,
                        examples: examples[l.id]!,
                        done: s.settings.libraryDone,
                        onTap: () => onLesson(l),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A lesson as a book cover: a position from it, level and progress.
class _LessonCard extends StatelessWidget {
  const _LessonCard({
    required this.lesson,
    required this.examples,
    required this.done,
    required this.onTap,
  });
  final LibraryLesson lesson;
  final List<Puzzle> examples;
  final Set<String> done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final solved = examples.where((e) => done.contains(e.id)).length;
    final cover = examples.isEmpty ? null : PuzzleSolver(examples.first);
    return SizedBox(
      width: 256,
      child: Material(
        color: p.panel,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.line),
          borderRadius: BorderRadius.circular(panelRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cover != null)
                IgnorePointer(
                  child: ChessBoard(
                    position: cover.position,
                    orientation: cover.solver,
                    showCoordinates: false,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lesson.title, style: theme.textTheme.titleMedium),
                    Text(
                      lesson.summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(lesson.level, style: theme.textTheme.labelSmall),
                        Text(
                          '$solved of ${examples.length} solved',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: examples.isEmpty ? 0 : solved / examples.length,
                      color: chartColor(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
