import 'endgames.dart';

/// A group of drills on one theme, easiest first.
class EndgameSubcategory {
  const EndgameSubcategory(this.id, this.title, this.drills);
  final String id;
  final String title;
  final List<EndgameDrill> drills;
}

class EndgameCategory {
  const EndgameCategory(this.id, this.title, this.subcategories);
  final String id;
  final String title;
  final List<EndgameSubcategory> subcategories;

  Iterable<EndgameDrill> get drills => subcategories.expand((s) => s.drills);
}

/// The endgame curriculum. Positions are classic textbook endings or small
/// teaching positions of our own. Every one is checked by
/// `test/endgame_catalog_test.dart` (legal, fits its place) and
/// `test/endgame_verify_test.dart` (Stockfish agrees it is a win or a draw).
/// Ids are saved with the player's progress: never rename or reuse one.
const endgameCategories = [
  EndgameCategory('checkmates', 'Checkmates', [
    EndgameSubcategory('two-rooks-mate', 'Two Rooks Mate', [
      EndgameDrill(
        id: 'two-rooks-1',
        title: 'Back-rank mate',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/R7/8/8/8/8/8/1R2K3 w - - 0 1',
        hint: 'One rook already cuts off the seventh rank, so the other mates on the back rank.',
        par: 1,
      ),
      EndgameDrill(
        id: 'two-rooks-2',
        title: 'Two moves to mate',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/8/8/8/8/8/1R6/R3K3 w - - 0 1',
        hint: 'Use one rook to fence the king in and the other to give the final check.',
        par: 2,
      ),
      EndgameDrill(
        id: 'two-rooks-3',
        title: 'The ladder',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '4k3/8/8/8/8/8/8/R3K2R w - - 0 1',
        hint: 'Cut the king off with one rook and check with the other, like a ladder.',
        par: 2,
      ),
      EndgameDrill(
        id: 'two-rooks-4',
        title: 'Rooks far apart',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '8/8/8/3k4/8/8/R7/K6R w - - 0 1',
        hint: 'Drive the king to the edge one rank at a time, keeping both rooks out of its reach.',
        par: 7,
      ),
    ]),
    EndgameSubcategory('queen-mate', 'Queen Mate', [
      EndgameDrill(
        id: 'queen-mate-1',
        title: 'Mate in one, or stalemate',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/8/5K2/8/8/8/6Q1/8 w - - 0 1',
        hint: 'Find the one queen move that mates, because most of the others stalemate or let go.',
        par: 1,
      ),
      EndgameDrill(
        id: 'queen-mate-2',
        title: 'King and queen',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '4k3/8/8/8/8/8/8/3QK3 w - - 0 1',
        hint: "Shrink the king's box with the queen, then bring your king, and watch for stalemate.",
        par: 8,
      ),
      EndgameDrill(
        id: 'queen-mate-3',
        title: 'Centralised king',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '8/8/8/3k4/8/8/7Q/K7 w - - 0 1',
        hint: 'Confine the king with the queen a knight move away, then walk your own king up.',
        par: 9,
      ),
    ]),
    EndgameSubcategory('rook-mate', 'Rook Mate', [
      EndgameDrill(
        id: 'rook-mate-1',
        title: 'Facing kings',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '4k3/8/4K3/8/8/8/8/R7 w - - 0 1',
        hint: 'With the kings facing each other, a rook check on the back rank is mate.',
        par: 1,
      ),
      EndgameDrill(
        id: 'rook-mate-2',
        title: 'King and rook',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '4k3/8/8/8/8/8/8/R3K3 w - - 0 1',
        hint: 'Kings face to face, then check with the rook to push the king back.',
        par: 12,
      ),
      EndgameDrill(
        id: 'rook-mate-3',
        title: 'Centralised king',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '8/8/8/3k4/8/8/8/R3K3 w - - 0 1',
        hint: 'Cut the king off with the rook, then march your king up to meet it.',
      ),
    ]),
    EndgameSubcategory('two-bishops-mate', 'Two Bishops Mate', [
      EndgameDrill(
        id: 'two-bishops-1',
        title: 'Corner mate',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/5K2/8/8/8/8/2B5/2B5 w - - 0 1',
        hint: 'One bishop checks along the long diagonal while the other covers the escape square.',
        par: 1,
      ),
      EndgameDrill(
        id: 'two-bishops-2',
        title: 'Mate in three',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/8/6K1/8/8/8/8/2BB4 w - - 0 1',
        hint: 'Put the bishops side by side on neighbouring diagonals and close the king in without stalemating it.',
        par: 3,
      ),
      EndgameDrill(
        id: 'two-bishops-3',
        title: 'Bishops from the back',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '8/8/8/3k4/8/2K5/8/2B2B2 w - - 0 1',
        hint: 'Use the bishops as a wall and the king as a helper, and drive the enemy king into a corner.',
      ),
    ]),
    EndgameSubcategory('bishop-knight-mate', 'Bishop and Knight Mate', [
      EndgameDrill(
        id: 'bishop-knight-1',
        title: 'Final blow',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: 'k7/3N4/1K6/8/8/1B6/8/8 w - - 0 1',
        hint: 'The knight already covers b8, so check along the diagonal with the bishop.',
        par: 1,
      ),
      EndgameDrill(
        id: 'bishop-knight-2',
        title: 'In the right corner',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: 'k7/8/1K6/8/8/8/8/4NB2 w - - 0 1',
        hint: 'Bring the knight and bishop into play together and mate in the corner the bishop controls.',
        par: 5,
      ),
      EndgameDrill(
        id: 'bishop-knight-3',
        title: 'Cornered',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '1k6/8/2K5/8/8/8/8/4NB2 w - - 0 1',
        hint: 'Drive the king toward the corner the bishop covers, and use the knight to take away its escape squares.',
        par: 8,
      ),
      EndgameDrill(
        id: 'bishop-knight-4',
        title: 'The wrong corner',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/8/5K2/8/8/8/8/4NB2 w - - 0 1',
        hint: 'The king is in the wrong corner, so herd it along the edge to the corner of the bishop colour.',
      ),
    ]),
    EndgameSubcategory('queen-vs-rook', 'Queen vs Rook', [
      EndgameDrill(
        id: 'queen-rook-1',
        title: 'Skewer the rook',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: 'r2k4/8/8/8/8/8/8/4K1Q1 w - - 0 1',
        hint: 'Check along the back rank so the king must move and the rook falls, then mate with queen and king.',
      ),
      EndgameDrill(
        id: 'queen-rook-2',
        title: 'Fork on the long diagonal',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '7k/8/8/8/3r4/8/8/K3Q3 w - - 0 1',
        hint: 'Check the king from a square that also attacks the rook, so the rook cannot be saved.',
        par: 12,
      ),
      EndgameDrill(
        id: 'queen-rook-3',
        title: 'Pinned rook',
        goal: EndgameGoal.win,
        finish: EndgameFinish.mate,
        fen: '8/8/8/8/8/1k6/2r5/K2Q4 w - - 0 1',
        hint: 'Use your king to take away the rook and king escape squares until the rook falls.',
        par: 11,
      ),
    ]),
  ]),
  EndgameCategory('pawn', 'Pawn', [
    EndgameSubcategory('winning-king-pawn', 'Winning King and Pawn', [
      EndgameDrill(
        id: 'king-pawn-win-1',
        title: 'The square of the pawn',
        goal: EndgameGoal.win,
        fen: '7k/8/8/8/1P6/8/8/K7 w - - 0 1',
        hint:
            'The king is outside the pawn square, so run the pawn to the end.',
      ),
      EndgameDrill(
        id: 'king-pawn-win-2',
        title: 'King and pawn: win',
        goal: EndgameGoal.win,
        fen: '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1',
        hint: 'Keep your king in front of the pawn and take the squares ahead of it.',
      ),
      EndgameDrill(
        id: 'king-pawn-win-3',
        title: 'Key squares',
        goal: EndgameGoal.win,
        fen: '8/8/2k5/8/3KP3/8/8/8 w - - 0 1',
        hint: 'Step in front of the pawn with the king to win the key squares.',
      ),
      EndgameDrill(
        id: 'king-pawn-win-4',
        title: 'Outside passed pawn',
        goal: EndgameGoal.win,
        fen: '8/5pk1/8/8/P2K4/8/8/8 w - - 0 1',
        hint: 'Push the far passed pawn to drag the black king away, then take the pawn it leaves behind.',
      ),
    ]),
    EndgameSubcategory('drawn-king-pawn', 'Drawn King and Pawn', [
      EndgameDrill(
        id: 'king-pawn-draw-1',
        title: 'King and pawn: draw',
        goal: EndgameGoal.draw,
        fen: '4k3/8/8/8/4P3/4K3/8/8 b - - 0 1',
        hint: 'Stay in front of the pawn and meet the white king face to face (the opposition).',
      ),
      EndgameDrill(
        id: 'king-pawn-draw-2',
        title: 'Rook pawn',
        goal: EndgameGoal.draw,
        fen: '7k/8/6K1/7P/8/8/8/8 b - - 0 1',
        hint: 'Stay in the corner, because stalemate saves a rook pawn when the king cannot be driven out.',
      ),
      EndgameDrill(
        id: 'king-pawn-draw-3',
        title: 'Opposition',
        goal: EndgameGoal.draw,
        fen: '8/4k3/8/4P3/4K3/8/8/8 b - - 0 1',
        hint: 'Block the pawn from the front and keep the opposition so the white king cannot get past.',
      ),
      EndgameDrill(
        id: 'king-pawn-draw-4',
        title: 'Attack the pawn',
        goal: EndgameGoal.draw,
        fen: '8/8/8/2k5/4P3/8/3K4/8 b - - 0 1',
        hint: 'Attack the pawn straight away, before the white king can come to its help.',
      ),
    ]),
    EndgameSubcategory('intermediate-wins', 'Intermediate Wins', [
      EndgameDrill(
        id: 'pawn-intermediate-win-1',
        title: 'Pawn breakthrough',
        goal: EndgameGoal.win,
        fen: '8/ppp4k/8/PPP5/8/8/7K/8 w - - 0 1',
        hint: 'Sacrifice with b6 so that one of your pawns breaks through and queens.',
      ),
      EndgameDrill(
        id: 'pawn-intermediate-win-2',
        title: 'Past the pawn',
        goal: EndgameGoal.win,
        fen: '8/3k4/8/8/4PK2/8/8/8 w - - 0 1',
        hint:
            'Move the king in front of the pawn to f5 to win the key squares.',
      ),
      EndgameDrill(
        id: 'pawn-intermediate-win-3',
        title: 'Outflank the king',
        goal: EndgameGoal.win,
        fen: '8/1k6/3p4/3P4/1K6/8/8/8 w - - 0 1',
        hint: 'March the king round the queenside to attack the blocked pawn from behind.',
      ),
    ]),
    EndgameSubcategory('intermediate-draws', 'Intermediate Draws', [
      EndgameDrill(
        id: 'pawn-intermediate-draw-1',
        title: 'Corresponding squares',
        goal: EndgameGoal.draw,
        fen: '8/8/8/3p1k2/1K1P4/8/8/8 b - - 0 1',
        hint: 'Answer each white king step with the matching square so that you keep the opposition.',
      ),
      EndgameDrill(
        id: 'pawn-intermediate-draw-2',
        title: 'Back to the centre',
        goal: EndgameGoal.draw,
        fen: '8/8/5k2/3p4/3P1K2/8/8/8 b - - 0 1',
        hint: 'Fall back with the king to meet the white king in opposition.',
      ),
      EndgameDrill(
        id: 'pawn-intermediate-draw-3',
        title: 'Give up the pawn',
        goal: EndgameGoal.draw,
        fen: '1k6/8/8/3p4/3P1K2/8/8/8 b - - 0 1',
        hint: 'Come back toward the centre, because you can lose the d5 pawn if you then win the opposition.',
      ),
    ]),
    EndgameSubcategory('advanced-wins', 'Advanced Wins', [
      EndgameDrill(
        id: 'pawn-advanced-win-1',
        title: 'Pawn race',
        goal: EndgameGoal.win,
        fen: '8/8/8/7P/p7/8/8/4K2k w - - 0 1',
        hint: 'Count the race: your pawn queens first, and the new queen stops the other pawn.',
      ),
      EndgameDrill(
        id: 'pawn-advanced-win-2',
        title: 'Kingside invasion',
        goal: EndgameGoal.win,
        fen: '8/4k3/3p4/3P4/6K1/8/8/8 w - - 0 1',
        hint: 'March the king up the kingside to attack the blocked pawn from the flank.',
      ),
      EndgameDrill(
        id: 'pawn-advanced-win-3',
        title: 'The long way round',
        goal: EndgameGoal.win,
        fen: '8/5k2/3p4/3P4/2K5/8/8/8 w - - 0 1',
        hint: 'Go round the queenside with the king, because the direct approach only draws.',
      ),
    ]),
    EndgameSubcategory('advanced-draws', 'Advanced Draws', [
      EndgameDrill(
        id: 'pawn-advanced-draw-1',
        title: 'Pawn race: hold',
        goal: EndgameGoal.draw,
        fen: '8/8/8/p2k3P/8/8/8/3K4 b - - 0 1',
        hint: 'Stop the h-pawn with your king while your own passed pawn keeps the white king busy.',
      ),
      EndgameDrill(
        id: 'pawn-advanced-draw-2',
        title: 'Far from the pawn',
        goal: EndgameGoal.draw,
        fen: '3k4/8/8/p6P/8/8/8/2K5 b - - 0 1',
        hint: 'Bring the king across in time to stop the h-pawn, because your a-pawn ties down the white king.',
      ),
      EndgameDrill(
        id: 'pawn-advanced-draw-3',
        title: 'Counterplay',
        goal: EndgameGoal.draw,
        fen: '8/8/8/p6P/6k1/8/8/2K5 b - - 0 1',
        hint: 'Keep your king in front of the h-pawn and use the a-pawn as counterplay.',
      ),
    ]),
  ]),
  EndgameCategory('rook', 'Rook', [
    EndgameSubcategory('winning-rook-endings', 'Winning Rook Endings', [
      EndgameDrill(
        id: 'rook-win-1',
        title: 'Cut the king off',
        goal: EndgameGoal.win,
        fen: '4k3/8/8/8/8/8/P6R/4K3 w - - 0 1',
        hint: 'Cut the black king off along a file with your rook, then run the pawn.',
      ),
      EndgameDrill(
        id: 'rook-win-2',
        title: 'Lucena: building a bridge',
        goal: EndgameGoal.win,
        fen: '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1',
        hint: 'Drive the enemy king further off, bring your rook to the fourth rank, and use it to block the checks.',
      ),
      EndgameDrill(
        id: 'rook-win-3',
        title: 'Lucena: rook on the wing',
        goal: EndgameGoal.win,
        fen: '2K1k3/2P5/8/8/8/8/5r2/3R4 w - - 0 1',
        hint: 'Build a bridge by bringing your rook to the fourth rank to shield your king from the checks.',
      ),
    ]),
    EndgameSubcategory('drawn-rook-endings', 'Drawn Rook Endings', [
      EndgameDrill(
        id: 'rook-draw-1',
        title: 'Philidor: rook defence',
        goal: EndgameGoal.draw,
        fen: '4k3/8/7r/4PK2/8/8/8/R7 b - - 0 1',
        hint: 'Keep your rook on the sixth rank until the pawn advances there, then check from behind.',
      ),
      EndgameDrill(
        id: 'rook-draw-2',
        title: 'Philidor: checks from behind',
        goal: EndgameGoal.draw,
        fen: '4k3/8/4PK2/8/8/8/6r1/7R b - - 0 1',
        hint: 'Once the pawn reaches the sixth rank, check from behind and keep checking.',
      ),
      EndgameDrill(
        id: 'rook-draw-3',
        title: 'Vancura position',
        goal: EndgameGoal.draw,
        fen: '8/6k1/P2r4/8/8/8/R7/6K1 b - - 0 1',
        hint: 'Keep your king on the short side and attack the pawn from the side with your rook.',
      ),
    ]),
    EndgameSubcategory('rook-vs-pawns', 'Rook vs Pawns', [
      EndgameDrill(
        id: 'rook-pawns-1',
        title: 'Two connected pawns',
        goal: EndgameGoal.win,
        fen: '5K2/8/7k/8/8/5pp1/8/6R1 w - - 0 1',
        hint: 'Capture one pawn at once, then bring the rook behind the other to stop it.',
      ),
      EndgameDrill(
        id: 'rook-pawns-2',
        title: 'Rook beside the pawns',
        goal: EndgameGoal.win,
        fen: '5K2/8/8/1k6/8/5pp1/5R2/8 w - - 0 1',
        hint: 'Take the pawn in front of your rook, then get behind the other pawn.',
      ),
      EndgameDrill(
        id: 'rook-pawns-3',
        title: 'Black king close by',
        goal: EndgameGoal.win,
        fen: '5K2/8/5k2/8/8/5pp1/8/6R1 w - - 0 1',
        hint: 'Even with the black king near, take a pawn first and then watch the other from behind.',
      ),
    ]),
  ]),
  EndgameCategory('minor-piece', 'Minor Piece', [
    EndgameSubcategory('bishop', 'Bishop', [
      EndgameDrill(
        id: 'bishop-1',
        title: 'Opposite-coloured bishops: run the pawn',
        goal: EndgameGoal.win,
        fen: '2B5/8/4P3/1k6/8/5K2/8/4b3 w - - 0 1',
        hint: "The queening square is light and Black's bishop is dark, so push the pawn.",
      ),
      EndgameDrill(
        id: 'bishop-2',
        title: 'Same-coloured bishops: offer a trade',
        goal: EndgameGoal.win,
        fen: '8/8/2P5/1b6/2k5/7B/8/7K w - - 0 1',
        hint: 'Offer a bishop trade, because after it the pawn cannot be stopped.',
      ),
      EndgameDrill(
        id: 'bishop-3',
        title: 'Opposite-coloured bishops: hold',
        goal: EndgameGoal.draw,
        fen: '8/8/6PK/8/5k2/8/2B5/2b5 b - - 0 1',
        hint: 'Use your king to stop the pawn, because your dark bishop cannot guard the light queening square.',
      ),
      EndgameDrill(
        id: 'bishop-4',
        title: 'Challenge the bishop',
        goal: EndgameGoal.win,
        fen: '3b4/8/6P1/2B5/5k2/8/8/K7 w - - 0 1',
        hint: 'Challenge the enemy bishop with Bd4 so that the g-pawn can run.',
      ),
    ]),
    EndgameSubcategory('knight', 'Knight', [
      EndgameDrill(
        id: 'knight-1',
        title: 'Escort the passed pawn',
        goal: EndgameGoal.win,
        fen: '8/8/3P4/1n1K1N2/8/2k5/8/8 w - - 0 1',
        hint: 'Push the passed pawn while your king and knight keep the enemy knight from stopping it.',
      ),
      EndgameDrill(
        id: 'knight-2',
        title: 'Trade into a pawn race',
        goal: EndgameGoal.win,
        fen: '8/8/8/2P5/5kn1/8/2N5/K7 w - - 0 1',
        hint: 'Push the pawn and trade knights, because the black king is too far to catch it.',
      ),
      EndgameDrill(
        id: 'knight-3',
        title: 'Blockade the pawn',
        goal: EndgameGoal.draw,
        fen: '8/1n6/5P2/8/8/4N3/1k6/5K2 b - - 0 1',
        hint:
            "Put the knight on d8 to control f7 and blockade the passed pawn.",
      ),
      EndgameDrill(
        id: 'knight-4',
        title: 'King to the rescue',
        goal: EndgameGoal.draw,
        fen: '8/2k5/5P1N/8/8/8/2n4K/8 b - - 0 1',
        hint: 'Bring your king toward the passed pawn, because the knight alone cannot stop it.',
      ),
    ]),
    EndgameSubcategory('knight-vs-bishop', 'Knight vs Bishop', [
      EndgameDrill(
        id: 'knight-bishop-1',
        title: 'Fork the bishop',
        goal: EndgameGoal.win,
        fen: '8/8/8/8/k3b3/3N4/1K2P3/8 w - - 0 1',
        hint: 'Fork the king and the bishop with the knight.',
      ),
      EndgameDrill(
        id: 'knight-bishop-2',
        title: 'Knight covers the pawn',
        goal: EndgameGoal.win,
        fen: '1b5N/8/4P3/3k2K1/8/8/8/8 w - - 0 1',
        hint: 'Push the passed pawn while the knight covers the squares the bishop needs.',
      ),
      EndgameDrill(
        id: 'knight-bishop-3',
        title: 'Bishop at a distance',
        goal: EndgameGoal.draw,
        fen: '4N3/8/1k1P4/8/8/8/4K1b1/8 b - - 0 1',
        hint: "Control the pawn's path on d7 from a distance with the bishop.",
      ),
      EndgameDrill(
        id: 'knight-bishop-4',
        title: 'Attack the pawn',
        goal: EndgameGoal.draw,
        fen: '8/3N4/2P5/8/8/2K5/8/2kb4 b - - 0 1',
        hint: 'Attack the c6 pawn from a distance with the bishop to hold the draw.',
      ),
    ]),
    EndgameSubcategory('knight-vs-pawns', 'Knight vs Pawns', [
      EndgameDrill(
        id: 'knight-pawns-1',
        title: 'Cover the queening square',
        goal: EndgameGoal.draw,
        fen: '8/8/6k1/8/8/8/4pN2/6K1 w - - 0 1',
        hint: 'Place the knight where it covers the queening square, so promoting only loses the pawn.',
      ),
      EndgameDrill(
        id: 'knight-pawns-2',
        title: 'Cover one, attack the other',
        goal: EndgameGoal.draw,
        fen: '8/7k/8/4N3/5p2/8/2p5/7K w - - 0 1',
        hint: 'Cover one queening square with the knight while it attacks the other pawn.',
      ),
      EndgameDrill(
        id: 'knight-pawns-3',
        title: 'Knight fork trap',
        goal: EndgameGoal.draw,
        fen: '8/k7/6K1/8/5p2/8/3Np3/8 w - - 0 1',
        hint: 'Cover the queening square on e1 with the knight and race your king to the f-pawn.',
      ),
      EndgameDrill(
        id: 'knight-pawns-4',
        title: 'Doubled pawns',
        goal: EndgameGoal.draw,
        fen: '8/8/8/6k1/8/3p2N1/3p4/7K w - - 0 1',
        hint: 'Attack the rear pawn with the knight before the black king arrives.',
      ),
    ]),
    EndgameSubcategory('bishop-vs-pawns', 'Bishop vs Pawns', [
      EndgameDrill(
        id: 'bishop-pawns-1',
        title: 'Cover the queening square',
        goal: EndgameGoal.draw,
        fen: '5k2/8/8/8/1K6/5B2/5p2/8 w - - 0 1',
        hint: 'Cover the queening square on f1 with the bishop from e2.',
      ),
      EndgameDrill(
        id: 'bishop-pawns-2',
        title: 'Control the diagonal',
        goal: EndgameGoal.draw,
        fen: '8/2B5/8/8/8/2K2p1k/8/8 w - - 0 1',
        hint: "Put the bishop on the long diagonal to control the pawn's path.",
      ),
      EndgameDrill(
        id: 'bishop-pawns-3',
        title: 'King against the pawn',
        goal: EndgameGoal.draw,
        fen: '8/7B/1k6/8/8/6K1/4p3/8 w - - 0 1',
        hint: 'Use the king, not the bishop: step next to the pawn to cover the queening square.',
      ),
      EndgameDrill(
        id: 'bishop-pawns-4',
        title: 'Rook pawn',
        goal: EndgameGoal.draw,
        fen: '6B1/K7/8/8/8/8/3k3p/8 w - - 0 1',
        hint: "Put the bishop on the long diagonal to cover the rook pawn's queening square.",
      ),
    ]),
  ]),
  EndgameCategory('queen', 'Queen', [
    EndgameSubcategory('basic-queen-endings', 'Basic Queen Endings', [
      EndgameDrill(
        id: 'queen-basic-1',
        title: 'Push the passed pawn',
        goal: EndgameGoal.win,
        fen: '2K5/8/6P1/2p4k/4P3/3Q4/8/7q w - - 0 1',
        hint: 'Advance the passed pawn to the seventh and let the queen keep the enemy queen busy.',
      ),
      EndgameDrill(
        id: 'queen-basic-2',
        title: 'Skewer the queen',
        goal: EndgameGoal.win,
        fen: '8/1Q3K2/8/5p2/2PP4/8/4k2q/8 w - - 0 1',
        hint:
            'Check along the second rank to skewer the king and win the queen.',
      ),
      EndgameDrill(
        id: 'queen-basic-3',
        title: 'Trade into a pawn ending',
        goal: EndgameGoal.win,
        fen: '8/8/8/8/6q1/5k2/KPQ5/8 w - - 0 1',
        hint: 'Check, then trade queens, because the extra pawn wins the king and pawn ending.',
      ),
    ]),
    EndgameSubcategory('defending-queen-endings', 'Defending Queen Endings', [
      EndgameDrill(
        id: 'queen-defend-1',
        title: 'Perpetual check',
        goal: EndgameGoal.draw,
        fen: '8/3Q4/P1P5/8/8/4q3/1P6/1K2k3 b - - 0 1',
        hint: 'You are far behind, so give perpetual check and never allow the white king to hide.',
      ),
      EndgameDrill(
        id: 'queen-defend-2',
        title: 'Checks from a distance',
        goal: EndgameGoal.draw,
        fen: '8/Q7/PP3P2/3q4/3k4/8/5K2/8 b - - 0 1',
        hint: 'Check from the side along the open files and keep the white king exposed.',
      ),
      EndgameDrill(
        id: 'queen-defend-3',
        title: 'Stalemate trap',
        goal: EndgameGoal.draw,
        fen: '5k2/1Q6/3P3K/6P1/8/4P3/q7/8 b - - 0 1',
        hint: 'Look for checks and a stalemate trap, because giving up the queen can leave White unable to win.',
      ),
      EndgameDrill(
        id: 'queen-defend-4',
        title: 'Perpetual on the long diagonal',
        goal: EndgameGoal.draw,
        fen: 'q7/8/3P2P1/8/4P2K/5k2/8/4Q3 b - - 0 1',
        hint: 'Keep checking along the long diagonal until the white king runs out of squares.',
      ),
    ]),
    EndgameSubcategory('advanced-queen-endings', 'Advanced Queen Endings', [
      EndgameDrill(
        id: 'queen-advanced-1',
        title: 'Cross-checks',
        goal: EndgameGoal.win,
        fen: '8/8/3Q4/8/2q4P/8/8/1k2K3 w - - 0 1',
        hint: 'Check, then check again so that the king and the queen are forked.',
      ),
      EndgameDrill(
        id: 'queen-advanced-2',
        title: 'Trade into a winning pawn ending',
        goal: EndgameGoal.win,
        fen: '8/8/8/1p2q1P1/6K1/3Q4/7k/8 w - - 0 1',
        hint: 'Check and force the queen trade, because the g-pawn wins the pawn ending.',
      ),
      EndgameDrill(
        id: 'queen-advanced-3',
        title: 'Pawn race',
        goal: EndgameGoal.win,
        fen: '4K3/8/1Q1P3k/8/7p/8/8/5q2 w - - 0 1',
        hint:
            'Queen the d-pawn first and trade into a pawn ending that you win.',
      ),
    ]),
    EndgameSubcategory('queen-vs-pawns', 'Queen vs Pawns', [
      EndgameDrill(
        id: 'queen-pawns-1',
        title: 'Centre pawn on the seventh',
        goal: EndgameGoal.win,
        fen: 'Q7/8/8/1K6/8/8/4pk2/8 w - - 0 1',
        hint: 'Use checks to pull the king in front of its pawn, then bring your own king up.',
      ),
      EndgameDrill(
        id: 'queen-pawns-2',
        title: 'Knight pawn on the seventh',
        goal: EndgameGoal.win,
        fen: '8/8/8/7K/8/6Q1/6p1/7k w - - 0 1',
        hint: 'Keep the black king shut in the corner while your own king walks up.',
      ),
      EndgameDrill(
        id: 'queen-pawns-3',
        title: 'Bishop pawn: promote',
        goal: EndgameGoal.draw,
        fen: '8/Q7/8/8/8/5K2/2pk4/8 b - - 0 1',
        hint: 'Promote the pawn at once, because the white king is too far away to win.',
      ),
      EndgameDrill(
        id: 'queen-pawns-4',
        title: 'Rook pawn: promote',
        goal: EndgameGoal.draw,
        fen: '3K4/Q7/8/8/8/8/2k4p/8 b - - 0 1',
        hint: 'Promote the rook pawn at once, because the white king is cut off from it.',
      ),
    ]),
  ]),
  EndgameCategory('imbalances', 'Imbalances', [
    EndgameSubcategory('rook-vs-minor-piece', 'Rook vs Minor Piece', [
      EndgameDrill(
        id: 'rook-minor-1',
        title: 'Support the pawn',
        goal: EndgameGoal.win,
        fen: '6K1/8/2P5/1k4p1/4R3/8/3b4/8 w - - 0 1',
        hint:
            'Push the passed pawn while your rook guards its queening square.',
      ),
      EndgameDrill(
        id: 'rook-minor-2',
        title: 'Skewer the bishop',
        goal: EndgameGoal.win,
        fen: '4R3/7K/8/k4P2/8/8/3p4/b7 w - - 0 1',
        hint: 'Check along the file to skewer the king and win the bishop.',
      ),
      EndgameDrill(
        id: 'rook-minor-3',
        title: 'Rook against a knight',
        goal: EndgameGoal.win,
        fen: '7R/1K6/6P1/4k3/3np3/8/8/8 w - - 0 1',
        hint: 'Push the g-pawn, because your rook already guards the queening square.',
      ),
      EndgameDrill(
        id: 'rook-minor-4',
        title: 'Hold against the rook',
        goal: EndgameGoal.draw,
        fen: '8/6b1/5k2/8/8/2p5/2K5/6R1 b - - 0 1',
        hint: 'Keep the king near the bishop and pawn so the rook cannot attack them both.',
      ),
    ]),
    EndgameSubcategory('rook-vs-two-minor-pieces', 'Rook vs Two Minor Pieces', [
      EndgameDrill(
        id: 'rook-two-minors-1',
        title: 'Fork king and knight',
        goal: EndgameGoal.win,
        fen: '8/4n3/8/R7/PK6/4kb2/8/8 w - - 0 1',
        hint: 'Check from e5 to fork the king and the knight.',
      ),
      EndgameDrill(
        id: 'rook-two-minors-2',
        title: 'Check and win the knight',
        goal: EndgameGoal.win,
        fen: '8/2k2b2/8/1K6/8/6P1/7R/2n5 w - - 0 1',
        hint:
            'Check along the c-file so that the rook also attacks the knight.',
      ),
      EndgameDrill(
        id: 'rook-two-minors-3',
        title: 'Pin the knight',
        goal: EndgameGoal.win,
        fen: '8/7k/8/K1b5/2Pp4/7n/8/3R4 w - - 0 1',
        hint: 'Pin the knight to the king along the h-file and win it.',
      ),
      EndgameDrill(
        id: 'rook-two-minors-4',
        title: 'Break up the pair',
        goal: EndgameGoal.draw,
        fen: '8/8/8/7R/1b2nk1K/7P/8/8 w - - 0 1',
        hint: 'Hit the bishop with the rook so that the minor pieces cannot work together.',
      ),
    ]),
    EndgameSubcategory('queen-vs-two-rooks', 'Queen vs Two Rooks', [
      EndgameDrill(
        id: 'queen-rooks-1',
        title: 'Check and pick up a rook',
        goal: EndgameGoal.win,
        fen: '2r5/5r2/8/8/3P4/4Q3/8/4K2k w - - 0 1',
        hint: 'Use checks to fork the king and a rook.',
      ),
      EndgameDrill(
        id: 'queen-rooks-2',
        title: 'Checks on the file',
        goal: EndgameGoal.win,
        fen: '3K4/7r/2r5/4Q3/8/4P3/k7/8 w - - 0 1',
        hint: 'Check the king until a rook is left hanging.',
      ),
      EndgameDrill(
        id: 'queen-rooks-3',
        title: 'Keep the rooks together',
        goal: EndgameGoal.draw,
        fen: '8/7k/5K2/8/8/1Q3P1r/4r3/8 b - - 0 1',
        hint: 'Keep the rooks defending each other so the queen has no target.',
      ),
      EndgameDrill(
        id: 'queen-rooks-4',
        title: 'Rooks against the passed pawn',
        goal: EndgameGoal.draw,
        fen: '1r6/8/2P5/K7/8/8/4kr2/7Q b - - 0 1',
        hint: 'Stop the passed pawn with the rooks and keep giving checks.',
      ),
    ]),
    EndgameSubcategory('basic-imbalances', 'Basic Imbalances', [
      EndgameDrill(
        id: 'imbalance-basic-1',
        title: 'Rook and bishop: bishop supports',
        goal: EndgameGoal.win,
        fen: '8/1k4K1/3Rp3/7B/r6P/8/8/8 w - - 0 1',
        hint: 'Protect the rook with the bishop and push the h-pawn.',
      ),
      EndgameDrill(
        id: 'imbalance-basic-2',
        title: 'Rook and bishop: win a pawn',
        goal: EndgameGoal.win,
        fen: '3k2K1/8/2R5/8/4p2r/5P2/6B1/8 w - - 0 1',
        hint: 'Win the e4 pawn, because the bishop supports the rook.',
      ),
      EndgameDrill(
        id: 'imbalance-basic-3',
        title: 'Trade rooks',
        goal: EndgameGoal.draw,
        fen: '1k6/8/1K6/2R5/6r1/8/5B2/8 b - - 0 1',
        hint: 'Trade the rooks, because a lone bishop cannot win.',
      ),
      EndgameDrill(
        id: 'imbalance-basic-4',
        title: 'Rook and knight: take the rook',
        goal: EndgameGoal.draw,
        fen: '8/8/8/8/5Nr1/R3K3/7k/8 b - - 0 1',
        hint: 'Check on the third rank so that you can take the rook and leave a lone knight.',
      ),
    ]),
    EndgameSubcategory('advanced-imbalances', 'Advanced Imbalances', [
      EndgameDrill(
        id: 'imbalance-advanced-1',
        title: 'Queen against rook and bishop',
        goal: EndgameGoal.win,
        fen: '1K6/8/3r4/5k2/4b3/1PQ5/8/8 w - - 0 1',
        hint: 'Bring the king up so that the rook and bishop cannot protect each other.',
      ),
      EndgameDrill(
        id: 'imbalance-advanced-2',
        title: 'Race the pawn',
        goal: EndgameGoal.draw,
        fen: '8/4K3/4R3/8/7k/8/4p1BP/5r2 b - - 0 1',
        hint: 'Give up the pawn for the white rook with e1=Q, then attack the bishop with your rook.',
      ),
      EndgameDrill(
        id: 'imbalance-advanced-3',
        title: 'Fortress',
        goal: EndgameGoal.draw,
        fen: '4k1K1/Q7/8/8/2r1p3/8/8/5b2 b - - 0 1',
        hint: 'Keep the bishop, rook and pawn defending one another so the queen cannot break in.',
      ),
      EndgameDrill(
        id: 'imbalance-advanced-4',
        title: 'Shield with the pawn',
        goal: EndgameGoal.draw,
        fen: '7K/r3b3/8/4p3/7k/8/3Q4/8 b - - 0 1',
        hint: 'Keep the rook and bishop together and use the e5 pawn as a shield.',
      ),
    ]),
  ]),
];

/// Every drill, in curriculum order.
final endgameDrills = [for (final c in endgameCategories) ...c.drills];
