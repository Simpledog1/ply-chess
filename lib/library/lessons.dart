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
    this.pinned = const [],
    this.shelf = 'Core tactics',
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

  /// Practice positions fixed by id, shown first and in this order, so a
  /// bigger or rebuilt puzzle pack never changes what a lesson shows or
  /// which positions the player has already solved. Free slots are filled
  /// from the catalogue as before.
  final List<String> pinned;

  /// The shelf of the Library the lesson stands on (one of
  /// [libraryShelves]).
  final String shelf;
}

/// The Library's shelves, in the order they are shown.
const libraryShelves = [
  'Core tactics',
  'Discoveries and lines',
  'Pulling pieces',
  'Timing and quiet play',
  'Checkmate patterns',
  'Pawns, kings and defence',
];

const _levels = ['Beginner', 'Intermediate', 'Advanced'];

/// The lessons of [shelf], easiest first (lessons of one level keep the
/// order they are written in).
List<LibraryLesson> lessonsOnShelf(String shelf) {
  final lessons = [
    for (final l in libraryLessons)
      if (l.shelf == shelf) l,
  ];
  final rank = {for (final l in lessons) l: _levels.indexOf(l.level)};
  // Dart's sort is not stable: break ties by the written order.
  final index = {for (final (i, l) in lessons.indexed) l: i};
  return lessons..sort((a, b) {
    final c = rank[a]!.compareTo(rank[b]!);
    return c != 0 ? c : index[a]!.compareTo(index[b]!);
  });
}

const examplesPerLesson = 4;

/// Practice positions per lesson id: the most popular puzzles of each theme
/// and level, in a fixed order so progress stays meaningful. No position
/// appears in two lessons.
Map<String, List<Puzzle>> libraryExamples(Iterable<Puzzle> catalogue) {
  final taken = <String>{};
  final reserved = {for (final l in libraryLessons) ...l.pinned};
  return {
    for (final l in libraryLessons) l.id: _pick(l, catalogue, taken, reserved),
  };
}

/// A position to show [lesson]'s idea with. It is never one of [practice]
/// (the positions lessons ask the player to solve), so showing its key move
/// gives no answer away. Short, popular ones at the lesson's level come
/// first. Null when the catalogue has no other puzzle of the theme.
Puzzle? lessonPreview(
  LibraryLesson lesson,
  Iterable<Puzzle> catalogue,
  Set<String> practice,
) {
  int fit(Puzzle p) =>
      p.rating >= lesson.minRating && p.rating <= lesson.maxRating ? 0 : 1;
  int order(Puzzle a, Puzzle b) {
    var c = fit(a).compareTo(fit(b));
    if (c == 0) c = a.playerMoves.compareTo(b.playerMoves);
    if (c == 0) c = (b.popularity ?? 0).compareTo(a.popularity ?? 0);
    if (c == 0) c = (b.plays ?? 0).compareTo(a.plays ?? 0);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  Puzzle? best;
  for (final p in catalogue) {
    if (p.importedAt != null || // the bundled pack only: stable over time
        practice.contains(p.id) ||
        !p.themes.contains(lesson.theme)) {
      continue;
    }
    if (best == null || order(p, best) < 0) best = p;
  }
  return best;
}

List<Puzzle> _pick(
  LibraryLesson lesson,
  Iterable<Puzzle> catalogue,
  Set<String> taken,
  Set<String> reserved,
) {
  final byId = {
    for (final p in catalogue)
      if (lesson.pinned.contains(p.id)) p.id: p,
  };
  final pinned = [
    for (final id in lesson.pinned)
      if (byId[id] != null) byId[id]!,
  ];
  final fits = [
    for (final p in catalogue)
      if (!taken.contains(p.id) &&
          !reserved.contains(p.id) &&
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
  final filled = fits.take(examplesPerLesson - pinned.length).toList()
    ..sort((a, b) => a.rating.compareTo(b.rating));
  final picked = [...pinned, ...filled];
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
    shelf: 'Core tactics',
    pinned: [
      'lichess:ndH5h',
      'lichess:9rJ6B',
      'lichess:9TnFl',
      'lichess:bEjn0',
    ],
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
    shelf: 'Core tactics',
    pinned: [
      'lichess:SDPuf',
      'lichess:afSsL',
      'lichess:AVJgk',
      'lichess:ntVHe',
    ],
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
    shelf: 'Core tactics',
    pinned: [
      'lichess:VhUvL',
      'lichess:kISbv',
      'lichess:wP5eY',
      'lichess:ZIQxi',
    ],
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
    shelf: 'Core tactics',
    pinned: [
      'lichess:isQj7',
      'lichess:zZ8cc',
      'lichess:5C8cJ',
      'lichess:KnzYF',
    ],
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
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:fvhhM',
      'lichess:okAje',
      'lichess:397L6',
      'lichess:9bHTG',
    ],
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
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:kLxrw',
      'lichess:siLCW',
      'lichess:T1Z6x',
      'lichess:twWyj',
    ],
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
    shelf: 'Pulling pieces',
    pinned: [
      'lichess:EFF5c',
      'lichess:Ie0W6',
      'lichess:pnEBD',
      'lichess:XQtqb',
    ],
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
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:wWRsV',
      'lichess:Vkfa7',
      'lichess:6B1yS',
      'lichess:semxA',
    ],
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
  LibraryLesson(
    id: 'defender',
    title: 'Remove the defender',
    level: 'Beginner',
    summary: 'Take the piece that guards.',
    theme: 'capturingDefender',
    shelf: 'Core tactics',
    pinned: [
      'lichess:RnLqb',
      'lichess:lvRYG',
      'lichess:KsVsl',
      'lichess:KZ2iY',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'A defended piece is only safe while its defender stays. If '
            'you capture the defender, or chase it away, the piece it '
            'was guarding is left hanging.',
      ),
      (
        'How to spot it',
        'Pick a target, list the pieces that defend it, then ask '
            'whether you can capture one of those defenders, even if it '
            'costs a little.',
      ),
      (
        'Watch out',
        'Count the exchange first. If taking the defender loses '
            'more than the target is worth, it is not a win.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'trapped',
    title: 'Trap a piece',
    level: 'Intermediate',
    summary: 'A piece with nowhere safe to go.',
    theme: 'trappedPiece',
    shelf: 'Core tactics',
    pinned: [
      'lichess:jlRKa',
      'lichess:LpWTu',
      'lichess:uEiuw',
      'lichess:mwYSE',
    ],
    minRating: 900,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'A piece can be won without a double attack. If every '
            'square it can move to is covered, simply attacking it wins '
            'it.',
      ),
      (
        'How to spot it',
        'Look for enemy pieces far from home, such as a bishop on '
            'the edge or a queen that has just taken a pawn. Count the '
            'safe squares they have left.',
      ),
      (
        'Order matters',
        'Take away the escape squares first and attack last. If you '
            'attack too early, the piece just walks away.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'discheck',
    title: 'Discovered check',
    level: 'Intermediate',
    summary: 'Move one piece, check with another.',
    theme: 'discoveredCheck',
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:YZvuc',
      'lichess:QcVcb',
      'lichess:z1ltj',
      'lichess:ICL5f',
    ],
    minRating: 800,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'When a piece steps off a line, the piece behind it can '
            'give check. The piece that moved is free to do something '
            'else, because your opponent has to answer the check first.',
      ),
      (
        'How to spot it',
        'Look for a bishop, rook or queen lined up with the enemy '
            'king behind one of your own pieces. Then ask where the '
            'front piece would do the most damage.',
      ),
      (
        'The payoff',
        'The moving piece often captures something or attacks the '
            'queen, so you win material while your opponent is busy '
            'with the check.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'doublecheck',
    title: 'Double check',
    level: 'Intermediate',
    summary: 'Two checks at once.',
    theme: 'doubleCheck',
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:waehH',
      'lichess:rMSkd',
      'lichess:aH0wx',
      'lichess:b7CKA',
    ],
    minRating: 900,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'A double check is a check from two pieces at the same '
            'time. You cannot capture or block two attackers with one '
            'move.',
      ),
      (
        'The rule',
        'The only reply is a king move. That makes a double check a '
            'way to drag the king into a mating net, even when the '
            'checking pieces could be captured.',
      ),
      (
        'How to spot it',
        'Look for a discovered check where the piece that moves '
            'also gives check. Then see where the king can go.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'xray',
    title: 'X-ray',
    level: 'Intermediate',
    summary: 'An attack through a piece.',
    theme: 'xRayAttack',
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:sTFdO',
      'lichess:qAUIs',
      'lichess:MgTSa',
      'lichess:GnChW',
    ],
    minRating: 1000,
    maxRating: 1800,
    sections: [
      (
        'The idea',
        'A rook, bishop or queen can attack or defend a square '
            'through an enemy piece on the same line. When the front '
            'piece is taken or moves, the one behind joins in.',
      ),
      (
        'How to spot it',
        'Imagine the piece in front is not there. Which squares and '
            'pieces does your piece reach? That is what it is really '
            'doing.',
      ),
      (
        'Count both sides',
        'When you count attackers and defenders of a square, '
            'include the pieces standing behind others on the same '
            'line.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'clearance',
    title: 'Clearance',
    level: 'Intermediate',
    summary: 'Get your own piece out of the way.',
    theme: 'clearance',
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:oqaz8',
      'lichess:oxzR2',
      'lichess:kJmZQ',
      'lichess:MLBFB',
    ],
    minRating: 1000,
    maxRating: 1800,
    sections: [
      (
        'The idea',
        'Sometimes your best plan is blocked by your own piece. A '
            'clearance move takes that piece away, ideally with a '
            'threat, so a square or a line is free for another piece.',
      ),
      (
        'How to spot it',
        'Ask where you would like a piece to go, then see what '
            'stands in the way. If a forcing move such as a check, '
            'capture or threat can move the blocker, play it first.',
      ),
      (
        'Tempo',
        'The point is time. If the clearing move forces a reply, '
            'your opponent has no time to deal with the plan it '
            'unlocks.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'interference',
    title: 'Interference',
    level: 'Advanced',
    summary: 'Cut the line between two pieces.',
    theme: 'interference',
    shelf: 'Discoveries and lines',
    pinned: [
      'lichess:tlTYh',
      'lichess:jJgZD',
      'lichess:oa9BR',
      'lichess:K62U6',
    ],
    minRating: 1100,
    maxRating: 1900,
    sections: [
      (
        'The idea',
        'Interference puts a piece between two enemy pieces that '
            'rely on each other, usually a defender and the piece it '
            'protects. Cut the link and one of them is left alone.',
      ),
      (
        'How to spot it',
        'Find enemy pieces that guard each other along a line or a '
            'diagonal. Ask whether one of your pieces can land between '
            'them, even at a cost.',
      ),
      (
        'Check the price',
        'The piece that lands in between is often attacked at once. '
            'Make sure what you win is worth it.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'decoy',
    title: 'Decoy',
    level: 'Intermediate',
    summary: 'Lure a piece onto a bad square.',
    theme: 'attraction',
    shelf: 'Pulling pieces',
    pinned: [
      'lichess:ShP8P',
      'lichess:R8FxR',
      'lichess:RX7U0',
      'lichess:XKyQ4',
    ],
    minRating: 1000,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'A decoy, also called attraction, offers something so that '
            'an enemy piece must capture and land on a square where it '
            'can be hit, such as a fork or a mate.',
      ),
      (
        'How to spot it',
        'Decide where you would like an enemy piece to stand, then '
            'look for a sacrifice that forces it there. It is the '
            'mirror of a deflection: you pull a piece onto a square '
            'instead of away from one.',
      ),
      (
        'The king',
        'The best target is the king. Pull it into the open and a '
            'check often finishes the job.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'intermezzo',
    title: 'In-between move',
    level: 'Advanced',
    summary: 'Do not recapture yet.',
    theme: 'intermezzo',
    shelf: 'Timing and quiet play',
    pinned: [
      'lichess:6rumR',
      'lichess:aFnPE',
      'lichess:euv6P',
      'lichess:DgL1e',
    ],
    minRating: 1100,
    maxRating: 1900,
    sections: [
      (
        'The idea',
        'An in-between move, or zwischenzug, is a stronger move '
            'played before the one everybody expects, such as a '
            'recapture. It is often a check or a threat that your '
            'opponent must answer.',
      ),
      (
        'How to spot it',
        'When your opponent captures something, pause before you '
            'recapture. Ask whether a check or a bigger threat can come '
            'first, and whether the recapture will still be there '
            'afterwards.',
      ),
      (
        'Check the follow-up',
        'Make sure the planned recapture still works after the in- '
            'between move. If it does not, just recapture.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'quiet',
    title: 'The quiet move',
    level: 'Advanced',
    summary: 'No check, no capture, still decisive.',
    theme: 'quietMove',
    shelf: 'Timing and quiet play',
    pinned: [
      'lichess:s5PGt',
      'lichess:Lp7Wh',
      'lichess:sti3P',
      'lichess:jIrSl',
    ],
    minRating: 1100,
    maxRating: 2000,
    sections: [
      (
        'The idea',
        'A quiet move makes no check and no capture, yet it wins. '
            'It prepares a threat that cannot be stopped, or it takes '
            'away your opponent\'s only defence.',
      ),
      (
        'How to spot it',
        'When every forcing move fails, ask what you would do if '
            'you could play two moves in a row. Then look for the move '
            'that makes the second one work.',
      ),
      (
        'Be patient',
        'Quiet moves feel slow. Work out your opponent\'s replies '
            'before you play one.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'zugzwang',
    title: 'Zugzwang',
    level: 'Advanced',
    summary: 'Any move makes it worse.',
    theme: 'zugzwang',
    shelf: 'Timing and quiet play',
    pinned: [
      'lichess:MW8M6',
      'lichess:Od4aY',
      'lichess:iaKuc',
      'lichess:ouj2a',
    ],
    minRating: 1000,
    maxRating: 1800,
    sections: [
      (
        'The idea',
        'Zugzwang is a position where the player to move would '
            'rather pass, because every legal move makes things worse. '
            'It is most common in endgames, where few pieces are left '
            'to move.',
      ),
      (
        'How to spot it',
        'Count your opponent\'s safe moves. If you can remove them '
            'one by one without giving them new ones, the move they are '
            'forced to make will hurt.',
      ),
      (
        'Keep a spare move',
        'Make sure you still have a safe waiting move yourself. '
            'Otherwise you may be the one in zugzwang.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'sacrifice',
    title: 'The sacrifice',
    level: 'Intermediate',
    summary: 'Give material to win more.',
    theme: 'sacrifice',
    shelf: 'Timing and quiet play',
    pinned: [
      'lichess:Uzx8h',
      'lichess:5up6Q',
      'lichess:EUhL7',
      'lichess:LK1tU',
    ],
    minRating: 900,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'A sacrifice gives up material for something worth more: '
            'checkmate, a larger amount of material, or a winning '
            'position. It is only good if you can see what you get '
            'back.',
      ),
      (
        'How to spot it',
        'Count your forcing moves: checks, captures and threats. '
            'They leave your opponent few replies, so you can calculate '
            'them to the end.',
      ),
      (
        'Check every reply',
        'Before you give a piece, make sure every answer fails, not '
            'only the one you expect.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'mate1',
    title: 'Mate in one',
    level: 'Beginner',
    summary: 'Spot the checkmate.',
    theme: 'mateIn1',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:yd6eW',
      'lichess:KPAlR',
      'lichess:BKLTK',
      'lichess:g2jQG',
    ],
    minRating: 600,
    maxRating: 1000,
    sections: [
      (
        'The idea',
        'Checkmate ends the game. The king is attacked and cannot '
            'move to a safe square, capture the attacker or block the '
            'line.',
      ),
      (
        'Check the checks',
        'Look at every check you have. For each one ask three '
            'things: can the king step away, can the checking piece be '
            'captured, and can the check be blocked?',
      ),
      (
        'Make it a habit',
        'Do this on every move, for your side and for your '
            'opponent. Many games end with a mate in one that somebody '
            'missed.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'mate3',
    title: 'Mate in three',
    level: 'Advanced',
    summary: 'Look three moves ahead.',
    theme: 'mateIn3',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:sjkQK',
      'lichess:caAYj',
      'lichess:IpjIP',
      'lichess:csZMf',
    ],
    minRating: 1100,
    maxRating: 1900,
    sections: [
      (
        'Start with checks',
        'In a mate in three you move, your opponent replies, you '
            'move again, and you mate on your third move. Start with '
            'checks and sacrifices, because they leave your opponent '
            'few replies.',
      ),
      (
        'Work backwards',
        'Ask which mating pattern could be on the board at the end, '
            'then what your first two moves must do to reach it.',
      ),
      (
        'Beat every reply',
        'A line that works against one answer is not enough. A '
            'forced mate has to beat every reply.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'smothered',
    title: 'Smothered mate',
    level: 'Intermediate',
    summary: 'A knight mates a boxed-in king.',
    theme: 'smotheredMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:RK65Z',
      'lichess:nfNO8',
      'lichess:3Sl53',
      'lichess:lrmYk',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'In a smothered mate a knight gives check and the king '
            'cannot move, because its own pieces fill every square '
            'around it. A knight check cannot be blocked, which is why '
            'a knight finishes the job.',
      ),
      (
        'How to spot it',
        'Look for a king in the corner or on the edge, surrounded '
            'by its own rook and pawns. If a knight can reach a square '
            'from which it attacks the king, the mate is on.',
      ),
      (
        'The classic way',
        'It often follows a queen sacrifice that forces the rook to '
            'capture, closing the last free square for the king.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'anastasia',
    title: 'Anastasia\'s mate',
    level: 'Intermediate',
    summary: 'Knight and rook against the edge.',
    theme: 'anastasiaMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:xKuGt',
      'lichess:lpDZl',
      'lichess:k06jr',
      'lichess:HjWoX',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'A knight and a rook trap a king on the edge of the board. '
            'The knight takes away escape squares, one of the king\'s '
            'own pawns blocks another, and the rook gives check along '
            'the edge.',
      ),
      (
        'How to spot it',
        'Look for a king on the edge of the board with one of its '
            'own pawns next to it, and an open line along the edge for '
            'your rook.',
      ),
      (
        'Build it',
        'Often you first place the knight on the right square, with '
            'a threat if you can, and then bring the rook to the open '
            'line.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'arabian',
    title: 'Arabian mate',
    level: 'Intermediate',
    summary: 'Rook and knight in the corner.',
    theme: 'arabianMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:exVQX',
      'lichess:PIAPA',
      'lichess:o5psP',
      'lichess:Xves5',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'The king is in the corner. Your rook gives check from the '
            'square beside it, and your knight, a knight\'s jump from '
            'the rook, protects the rook and covers the last escape '
            'square.',
      ),
      (
        'How to spot it',
        'Look for a king in the corner and a rook that can reach '
            'the square next to it, with a knight ready to protect the '
            'rook.',
      ),
      (
        'Check the support',
        'The rook must be protected, otherwise the king simply '
            'captures it. Make sure the knight really covers the right '
            'squares.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'boden',
    title: 'Boden\'s mate',
    level: 'Intermediate',
    summary: 'Two bishops on crossing diagonals.',
    theme: 'bodenMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:BYNlA',
      'lichess:Cg6UE',
      'lichess:tPqgR',
      'lichess:0AgtT',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'Two bishops attack the king along crossing diagonals while '
            'its own pieces block the way out. The king is often '
            'castled on the queenside.',
      ),
      (
        'How to spot it',
        'Look for a king with its own pieces close around it, and '
            'bishops, or squares for bishops, on two diagonals that '
            'meet at the king. A sacrifice, often of the queen, can '
            'open one of the diagonals.',
      ),
      (
        'Long diagonals',
        'Bishops placed on open diagonals early often decide such '
            'positions from far away.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'opera',
    title: 'Opera mate',
    level: 'Intermediate',
    summary: 'Rook check, bishop covers.',
    theme: 'operaMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:vQAdz',
      'lichess:mTNC7',
      'lichess:5qoxb',
      'lichess:o7OYq',
    ],
    minRating: 800,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'The name comes from a famous game played at the opera. A '
            'rook gives check along the back rank while a bishop '
            'controls the king\'s escape squares, and the king\'s own '
            'pieces block the rest.',
      ),
      (
        'How to spot it',
        'Look for a king with few free squares and a bishop that '
            'already eyes the squares next to it. Then see whether a '
            'rook can reach the back rank with check.',
      ),
      (
        'Pins help',
        'A pinned piece cannot capture the checking rook. Look for '
            'pins that remove the last defender.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'dovetail',
    title: 'Dovetail mate',
    level: 'Advanced',
    summary: 'Queen next to the king.',
    theme: 'dovetailMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:wXSJe',
      'lichess:u0TMc',
      'lichess:PMqdD',
      'lichess:YcR9z',
    ],
    minRating: 1000,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'The queen gives check from a square right next to the '
            'king, protected by another piece. The king\'s only two '
            'escape squares are blocked by its own pieces.',
      ),
      (
        'How to spot it',
        'Look for a king hemmed in by its own pieces, and a square '
            'beside it where your queen could land with support.',
      ),
      (
        'Protect the queen',
        'If the queen is not protected, the king just takes it. '
            'Check the support first.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'hook',
    title: 'Hook mate',
    level: 'Advanced',
    summary: 'Rook, knight and pawn.',
    theme: 'hookMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:OMJpK',
      'lichess:dUB0J',
      'lichess:I4gC5',
      'lichess:I7GuZ',
    ],
    minRating: 1000,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'A rook gives checkmate and is protected by a knight, which '
            'is in turn protected by a pawn. One of the king\'s own '
            'pawns blocks its way out.',
      ),
      (
        'How to spot it',
        'Look for a king on the edge of the board with one of its '
            'own pawns beside it, and a rook that can reach the square '
            'next to the king.',
      ),
      (
        'Check each support',
        'The rook must be protected, or the king takes it. Make '
            'sure the knight and the pawn are really where they need to '
            'be.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'epaulette',
    title: 'Epaulette mate',
    level: 'Intermediate',
    summary: 'A king boxed in at its sides.',
    theme: 'epauletteMate',
    shelf: 'Checkmate patterns',
    pinned: [
      'lichess:petTv',
      'lichess:slBBV',
      'lichess:gkQB2',
      'lichess:pC8FZ',
    ],
    minRating: 800,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'The king\'s own pieces stand on both sides of it, like '
            'epaulettes on the shoulders of a uniform, so it cannot '
            'move sideways. A check from the front then ends the game.',
      ),
      (
        'How to spot it',
        'Look for a king on its back rank with a piece on each '
            'side, and a file or diagonal along which your queen or '
            'rook can check.',
      ),
      (
        'Take the front',
        'The king has only the squares in front of it left, so make '
            'sure your checking piece covers them.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'promotion',
    title: 'Promotion',
    level: 'Beginner',
    summary: 'A pawn that gets to the end becomes a queen.',
    theme: 'promotion',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:xcW6J',
      'lichess:dKeb5',
      'lichess:erSYy',
      'lichess:FLEoz',
    ],
    minRating: 600,
    maxRating: 1300,
    sections: [
      (
        'The idea',
        'A pawn that reaches the last rank turns into a queen, '
            'rook, bishop or knight. A queen is worth about nine pawns, '
            'so a pawn one step away is a huge threat.',
      ),
      (
        'How to spot it',
        'Count the squares to the last rank and ask which enemy '
            'pieces can stop the pawn. A check or a capture often '
            'clears the way, and sometimes a sacrifice removes the '
            'blocker.',
      ),
      (
        'Watch out',
        'A promotion square covered by an enemy piece is no good '
            'unless you can remove that piece first.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'underpromotion',
    title: 'Under-promotion',
    level: 'Advanced',
    summary: 'Sometimes a knight is better than a queen.',
    theme: 'underPromotion',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:xoH96',
      'lichess:Ya09o',
      'lichess:zUEZB',
      'lichess:VWKmA',
    ],
    minRating: 600,
    maxRating: 2800,
    sections: [
      (
        'The idea',
        'You may promote to a rook, bishop or knight instead of a '
            'queen. It is rare, but a knight can give check or fork '
            'from the promotion square, and promoting to a queen can '
            'cause stalemate where a rook does not.',
      ),
      (
        'How to spot it',
        'Ask what each piece would do on the promotion square. A '
            'knight that forks the king and another piece, or a rook '
            'that avoids stalemate, can win the game.',
      ),
      (
        'Habit',
        'Always check the queen first, then the knight, then the '
            'rest.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'enpassant',
    title: 'En passant',
    level: 'Intermediate',
    summary: 'A capture that exists for one move only.',
    theme: 'enPassant',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:CNBVg',
      'lichess:rOhQo',
      'lichess:mEiaI',
      'lichess:ZodeV',
    ],
    minRating: 1000,
    maxRating: 2000,
    sections: [
      (
        'The idea',
        'When a pawn moves two squares and lands beside an enemy '
            'pawn, that pawn may capture it as if it had moved only one '
            'square. The right exists for one move only.',
      ),
      (
        'How to spot it',
        'In puzzles it is often a surprise that opens a line, wins '
            'a pawn or gives a discovered check. Whenever an enemy pawn '
            'has just jumped two squares, check whether you can take '
            'it.',
      ),
      (
        'Both ways',
        'The rule works for both sides, so look at your own pawn '
            'moves too.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'advancedpawn',
    title: 'Advanced pawn',
    level: 'Beginner',
    summary: 'A pawn far from home.',
    theme: 'advancedPawn',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:QKR3I',
      'lichess:z5IHr',
      'lichess:ksrEr',
      'lichess:RXYqj',
    ],
    minRating: 700,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'An advanced pawn, on your sixth or seventh rank, cramps '
            'the enemy position and threatens to promote. The enemy '
            'pieces have to stay close to stop it.',
      ),
      (
        'How to spot it',
        'Look for a pawn that can step forward with tempo or '
            'capture something on its way. Supported by a piece it is '
            'strong; alone it is a target.',
      ),
      ('Add a threat', 'A push that also attacks a piece wins time.'),
    ],
  ),
  LibraryLesson(
    id: 'exposedking',
    title: 'Exposed king',
    level: 'Intermediate',
    summary: 'A king without cover.',
    theme: 'exposedKing',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:uV1Bu',
      'lichess:6IYuG',
      'lichess:Lbjpv',
      'lichess:KDKwo',
    ],
    minRating: 800,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'A king with few pawns or pieces around it can be attacked '
            'from several directions. Checks gain time, so even a small '
            'lead in attackers is often enough.',
      ),
      (
        'How to spot it',
        'Count the pieces you can bring and the squares the king '
            'can use. Look for checks first, then for sacrifices that '
            'remove the last bit of cover.',
      ),
      (
        'Have a plan',
        'If the attack stops, the king may end up safer than '
            'before. Calculate before you open the position.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'f2f7',
    title: 'Attack on f7 and f2',
    level: 'Beginner',
    summary: 'The weak points at the start.',
    theme: 'attackingF2F7',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:nC7Nw',
      'lichess:gzBoQ',
      'lichess:VtpPW',
      'lichess:8O3B0',
    ],
    minRating: 700,
    maxRating: 1500,
    sections: [
      (
        'The idea',
        'At the start of a game the pawn on f7 (f2 for Black) is '
            'defended only by the king. Bishops, knights and the queen '
            'all aim at it from the opening.',
      ),
      (
        'How to spot it',
        'Look for a bishop on c4 or a knight on g5, together with a '
            'queen that can reach f3 or h5. If the pawn falls with '
            'check, the king is exposed.',
      ),
      (
        'Both ways',
        'The same pawn is the weak point in your own camp. Develop '
            'your pieces and watch it.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'defence',
    title: 'Defensive tactics',
    level: 'Intermediate',
    summary: 'Find the only move that holds.',
    theme: 'defensiveMove',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:cqU6U',
      'lichess:D0j2G',
      'lichess:aKLGo',
      'lichess:ezOJt',
    ],
    minRating: 900,
    maxRating: 1700,
    sections: [
      (
        'The idea',
        'In a defensive puzzle you are in trouble and one move, or '
            'very few, save the game. Find your opponent\'s threat '
            'first.',
      ),
      (
        'How to spot it',
        'Ask what your opponent wants to play next. Then look at '
            'checks, captures and moves that take away the key square '
            'or defender.',
      ),
      (
        'Counterattack',
        'The best defence is often a counter-threat or a sacrifice '
            'that changes the structure.',
      ),
    ],
  ),
  LibraryLesson(
    id: 'escape',
    title: 'Escape with a draw',
    level: 'Intermediate',
    summary: 'You are worse: find the way out.',
    theme: 'equality',
    shelf: 'Pawns, kings and defence',
    pinned: [
      'lichess:ass4Q',
      'lichess:uR7Tp',
      'lichess:8KpEb',
      'lichess:Iri6p',
    ],
    minRating: 800,
    maxRating: 1600,
    sections: [
      (
        'The idea',
        'When you are clearly worse, a draw is a good result. Many '
            'positions hide a resource such as a perpetual check, a '
            'stalemate trick or a fortress.',
      ),
      (
        'How to spot it',
        'Look for repeated checks, a king that cannot be attacked, '
            'or a way to leave your opponent with no legal move.',
      ),
      (
        'Change the goal',
        'In these puzzles you are not trying to win. Find the move '
            'that makes the position equal.',
      ),
    ],
  ),
];
