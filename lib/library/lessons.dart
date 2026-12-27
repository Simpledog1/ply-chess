/// The built-in lessons. The text is written for Ply; the practice
/// positions are picked from the puzzle catalogue (Lichess, CC0).
library;

import '../training/puzzle.dart';

class LibraryLesson {
  const LibraryLesson({
    required this.id,
    required this.title,
    required this.level,
    required this.summary,
    required this.theme,
    required this.sections,
    this.minRating = 800,
    this.maxRating = 1400,
  });

  final String id;
  final String title;
  final String level;
  final String summary;

  /// Lichess theme tag the practice positions carry.
  final String theme;

  /// (heading, text) pairs.
  final List<(String, String)> sections;
  final int minRating;
  final int maxRating;
}

const examplesPerLesson = 4;

/// Practice positions per lesson id: the most popular puzzles of each theme
/// and level, in a fixed order so progress stays meaningful. No position
/// appears in two lessons.
Map<String, List<Puzzle>> libraryExamples(Iterable<Puzzle> catalogue) {
  final taken = <String>{};
  return {for (final l in libraryLessons) l.id: _pick(l, catalogue, taken)};
}

List<Puzzle> _pick(
  LibraryLesson lesson,
  Iterable<Puzzle> catalogue,
  Set<String> taken,
) {
  final fits = [
    for (final p in catalogue)
      if (!taken.contains(p.id) &&
          p.source == 'lichess' &&
          p.themes.contains(lesson.theme) &&
          p.rating >= lesson.minRating &&
          p.rating <= lesson.maxRating &&
          p.playerMoves <= 3 &&
          p.importedAt == null) // the bundled pack only: stable over time
        p,
  ];
  fits.sort((a, b) {
    final c = (b.popularity ?? 0).compareTo(a.popularity ?? 0);
    if (c != 0) return c;
    final n = (b.plays ?? 0).compareTo(a.plays ?? 0);
    return n != 0 ? n : a.id.compareTo(b.id);
  });
  final picked = fits.take(examplesPerLesson).toList()
    ..sort((a, b) => a.rating.compareTo(b.rating));
  taken.addAll(picked.map((p) => p.id));
  return picked;
}

const libraryLessons = [
  LibraryLesson(
    id: 'hanging',
    title: 'Loose pieces',
    level: 'Beginner',
    summary: 'Win what is not defended.',
    theme: 'hangingPiece',
    maxRating: 1300,
    sections: [
      (
        'The idea',
        'A piece with no defender is loose. If you can capture it without '
            'losing more than you take, you simply win material. Most games '
            'below master level are decided this way.',
      ),
      (
        'Before every move',
        'Look at each enemy piece and ask who defends it. Then look at your '
            'own and ask the same. Do it after every move your opponent '
            'makes, because the move may have taken a defender away.',
      ),
      (
        'Watch out',
        'A free piece can be bait. Before taking it, check which of your '
            'pieces stops doing its job when your capturer moves.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'fork',
    title: 'The fork',
    level: 'Beginner',
    summary: 'One piece, two targets.',
    theme: 'fork',
    sections: [
      (
        'The idea',
        'A fork attacks two things at once. Your opponent can usually save '
            'only one of them, so you collect the other.',
      ),
      (
        'Where to look',
        'Knights are the classic forkers because the pieces they attack '
            'cannot attack back along the same path. Queens and pawns fork '
            'often too. Targets are the king, undefended pieces and pieces '
            'worth more than the attacker.',
      ),
      (
        'Find it',
        'Look for a square from which your piece hits two valuable targets, '
            'then check that the square is safe, or that taking your forker '
            'costs your opponent something.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'pin',
    title: 'The pin',
    level: 'Beginner',
    summary: 'A piece that cannot move.',
    theme: 'pin',
    sections: [
      (
        'The idea',
        'A pinned piece cannot move without exposing something more '
            'valuable behind it. Against a king it may not move at all.',
      ),
      (
        'Use it',
        'A pinned piece is a poor defender and an easy target. Attack it '
            'again, especially with a pawn, or capture what it only seems to '
            'protect.',
      ),
      (
        'Who can pin',
        'Only bishops, rooks and queens, because a pin needs a straight '
            'line through the pinned piece.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'skewer',
    title: 'The skewer',
    level: 'Intermediate',
    summary: 'A pin the other way round.',
    theme: 'skewer',
    minRating: 900,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'In a skewer the more valuable piece stands in front. When it steps '
            'out of the line, you take the one behind.',
      ),
      (
        'Where to look',
        'Kings and queens on the same rank, file or diagonal. A check that '
            'forces the king aside often wins whatever stood behind it.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'discovered',
    title: 'Discovered attack',
    level: 'Intermediate',
    summary: 'Move one piece to open a line for another.',
    theme: 'discoveredAttack',
    minRating: 1000,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'Moving a piece opens the line of one behind it. You make two '
            'threats with a single move: one by the piece that moved and one '
            'by the piece it uncovered.',
      ),
      (
        'The strongest form',
        'A discovered check forces your opponent to deal with the king, so '
            'the moving piece can go almost anywhere, even where it could '
            'normally be taken.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'backrank',
    title: 'Back-rank mate',
    level: 'Beginner',
    summary: 'The king boxed in by its own pawns.',
    theme: 'backRankMate',
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'A castled king behind three unmoved pawns has no square forward. A '
            'rook or queen check along the back rank can be mate.',
      ),
      (
        'Attack',
        'Count the defenders of the entry square. If you have one attacker '
            'more, or can deflect a defender, the mate works.',
      ),
      (
        'Defence',
        'Make an escape square with a pawn move when you have a quiet '
            'moment, or keep a piece guarding the back rank.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'deflection',
    title: 'Deflection',
    level: 'Intermediate',
    summary: 'Drag the defender away.',
    theme: 'deflection',
    minRating: 1100,
    maxRating: 1900,
    sections: [
      (
        'The idea',
        'When one piece holds your opponent\'s position together, force it '
            'to leave: attack it, trade it, or offer it something it cannot '
            'refuse.',
      ),
      (
        'How to spot it',
        'Find your threat that almost works, name the one piece stopping it, '
            'then look for any forcing move against that piece.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'mate2',
    title: 'Mate in two',
    level: 'Intermediate',
    summary: 'Calculate the reply, then finish.',
    theme: 'mateIn2',
    minRating: 900,
    maxRating: 1600,
    sections: [
      (
        'Checks first',
        'Look at every check, including sacrifices. For each one, list the '
            'replies: there are usually very few.',
      ),
      (
        'Then the quiet move',
        'If no check works, look for a move that takes away the king\'s last '
            'squares and threatens a mate nothing can stop.',
      ),
    ],
  ),
];
