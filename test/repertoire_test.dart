// Repertoires: studies keep their variations, comments and arrows, every
// branch is drilled once, and only real mistakes set a position back.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/online/study_import.dart';
import 'package:ply/training/repertoire.dart';
import 'package:ply/training/repertoire_drill.dart';
import 'package:ply/training/repertoire_store.dart';

import 'opening_drill_test.dart' show evals, mv;

/// As Lichess exports it: two chapters, nested variations, comments over
/// several lines, arrows, circles and marked mistakes.
const study = '''
[Event "Italian: Main line"]
[StudyName "Italian"]
[ChapterName "Main line"]
[Orientation "white"]
[Result "*"]

{ Fast development. }
1. e4 { [%cal Ge2e4,Rd2d4][%csl Ye5] Take the centre.

[%cal Bf1c4] } 1... e5 (1... f6? { Weakens the king. } 2. d4 \$1) (1... c5 2. Nf3 (2. c3 d5 (2... Nf6 3. e5))) 2. Nf3 (2. Qh5? { Too early. } 2... Nc6) 2... Nc6 { [%cal Gf1c4] } 3. Bc4 { The Italian. } *

[Event "Italian: Move order"]
[StudyName "Italian"]
[ChapterName "Move order"]
[Orientation "white"]
[Result "*"]

1. Nf3 Nc6 2. e4 e5 3. Bc4 Bc5 4. c3 *
''';

(RepertoireChapter, Side) chapter(String moves, [Side side = Side.white]) =>
    (parseRepertoire('$moves *').chapters.single, side);

/// Lets the line play until the player is asked or it ends.
void run(RepertoireDrill d) {
  while (d.advance() != null) {}
}

void main() {
  var now = DateTime(2026, 12, 30);
  RepertoireStore memory() => RepertoireStore(null, () => now);
  setUp(() => now = DateTime(2026, 12, 30));

  group('reading a study', () {
    final chapters = parseRepertoire(study).chapters;
    final root = chapters.first.root;

    test('chapters, names and sides', () {
      expect(chapters.map((c) => c.name), ['Main line', 'Move order']);
      expect(chapters.map((c) => c.study).toSet(), {'Italian'});
      expect(chapters.map((c) => c.detected).toSet(), {Side.white});
      expect(root.note, 'Fast development.');
    });

    test('nested variations', () {
      final e4 = root.children.single;
      expect(e4.children.map((n) => n.san), ['e5', 'f6', 'c5']);
      final c5 = e4.children[2];
      expect(c5.children.map((n) => n.san), ['Nf3', 'c3']);
      expect(c5.children[1].children.map((n) => n.san), ['d5', 'Nf6']);
      expect(c5.children[1].children[1].children.single.san, 'e5');
    });

    test('comments and %cal / %csl marks, over blank lines too', () {
      final e4 = root.children.single;
      expect(e4.note, 'Take the centre.');
      expect(e4.shapes.map((s) => '$s'), ['Ge2e4', 'Rd2d4', 'Ye5', 'Bf1c4']);
      expect(e4.shapes[2].from, e4.shapes[2].to);
    });

    test(
      'marked mistakes are never the player\'s, but the opponent\'s stay',
      () {
        final white = [for (final n in chapters.first.nodes(Side.white)) n.san];
        expect(white, isNot(contains('Qh5')));
        expect(white, containsAll(['f6', 'd4']));
        final black = [for (final n in chapters.first.nodes(Side.black)) n.san];
        expect(black, contains('Qh5'));
        expect(black, isNot(contains('f6')));
      },
    );

    test('the side comes from the name when no header says it', () {
      final c = parseRepertoire('[Event "Caro-Kann for Black"]\n\n1. e4 c6 *')
          .chapters
          .single;
      expect(c.detected, Side.black);
      expect(chapter('1. e4 e5').$1.detected, isNull);
    });

    test('illegal branches, other variants and empty chapters', () {
      final r = parseRepertoire(
        '[Event "a"]\n\n1. e4 e5 (1... Ke4 2. d4) 2. Nf3 *\n\n'
        '[Event "b"]\n[Variant "Atomic"]\n\n1. e4 *\n\n'
        '[Event "c"]\n\n{ Only text } *\n',
      );
      expect(r.skipped, 2);
      expect(r.chapters.single.root.children.single.children, hasLength(1));
      expect(() => parseRepertoire('hello'), throwsFormatException);
    });

    test('Windows line ends and a byte order mark', () {
      final r = parseRepertoire('\uFEFF${study.replaceAll('\n', '\r\n')}');
      expect(r.chapters, hasLength(2));
      expect(r.chapters.first.name, 'Main line');
    });
  });

  group('progress', () {
    test('a transposition is one position', () {
      final s = memory();
      final a = chapter('1. d4 Nf6 2. c4 e6 3. Nc3');
      final b = chapter('1. c4 Nf6 2. d4 e6 3. Nc3');
      // Start, after 1.d4 Nf6, after 1.c4 Nf6, and one shared position.
      expect(s.statusOf([a, b]).total, 4);
    });

    test('grows 1, 3, 7, 21 and 60 days and falls back on a miss', () async {
      final s = memory();
      final days = <int>[];
      for (var i = 0; i < 6; i++) {
        await s.record(Side.white, 'k', ['e2e4'], right: true);
        final p = s.progressOf(Side.white, 'k', ['e2e4'])!;
        days.add(p.due.difference(now).inDays);
        now = p.due;
      }
      expect(days, [1, 3, 7, 21, 60, 60]);
      final p = s.progressOf(Side.white, 'k', ['e2e4'])!;
      expect((p.mastered, p.streak), (true, 6));
      await s.record(Side.white, 'k', ['e2e4'], right: false);
      expect((p.box, p.streak, s.isDue(p)), (0, 0, true));
    });

    test(
      'importing a study again keeps progress and sides, on disk too',
      () async {
        final dir = Directory.systemTemp.createTempSync('ply_rep');
        addTearDown(() => dir.deleteSync(recursive: true));
        final s = RepertoireStore(dir, () => now);
        const url = 'https://lichess.org/study/abcdefgh';
        final r = await s.add(
          const ImportedPgn(study, name: 'Italian', source: url),
        );
        final start = r.chapters.first.root.key;
        await s.record(Side.white, start, ['e2e4'], right: true);
        await s.setSide(r, r.chapters[1], Side.black);
        await s.add(
          ImportedPgn(
            study.replaceFirst('3. Bc4 { The Italian. }', '3. Bb5'),
            name: 'Italian 2',
            source: url,
          ),
        );
        final again = RepertoireStore(dir, () => now);
        await again.load();
        final back = again.items.single;
        expect(back.name, 'Italian 2');
        expect(back.sideOf(back.chapters[1]), Side.black);
        expect(again.progressOf(Side.white, start, ['e2e4'])!.box, 1);
      },
    );

    test('two pasted PGNs never overwrite each other', () async {
      final s = memory();
      const a = ImportedPgn('1. e4 *', name: 'x', source: '');
      await s.add(a);
      await s.add(const ImportedPgn('1. d4 *', name: 'x', source: ''));
      await s.add(a);
      expect(s.items, hasLength(2));
    });

    test('an unreadable file is kept aside', () async {
      final dir = Directory.systemTemp.createTempSync('ply_rep');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/repertoires.json').writeAsStringSync('{broken');
      final s = RepertoireStore(dir);
      await s.load();
      expect(s.items, isEmpty);
      expect(s.loadError, isNotNull);
      expect(dir.listSync().single.path, contains('corrupt'));
    });
  });

  group('drilling', () {
    final book = OpeningBook.parse(['eco\tname\tpgn\nA00\tDutch\t1. d4\n']);

    /// Answers every question with the recommended move; the questions asked.
    Future<List<String>> solve(RepertoireDrill d) async {
      final asked = <String>[];
      for (var i = 0; i < 500 && d.phase != RepertoirePhase.finished; i++) {
        run(d);
        if (d.phase == RepertoirePhase.asking) {
          asked.add(d.node.key);
          await d.play(mv(d.recommended!.uci!));
        }
        d.nextLine();
      }
      return asked;
    }

    test('every branch is covered and no position is asked twice', () async {
      final s = memory();
      final r = parseRepertoire(study).chapters;
      final d = RepertoireDrill([for (final c in r) (c, Side.white)], s);
      final asked = await solve(d);
      expect(asked.toSet().length, asked.length);
      expect(
        asked,
        hasLength(s.statusOf([for (final c in r) (c, Side.white)]).total),
      );
      // The opponent's 1...f6? is there to be punished.
      final f6 = r.first.root.children.single.children[1];
      expect(asked, contains(f6.key));
      expect((d.phase, d.missed), (RepertoirePhase.finished, 0));
      // Nothing is due straight after.
      expect(
        RepertoireDrill([(r.first, Side.white)], s).phase,
        RepertoirePhase.finished,
      );
    });

    test('as Black the opponent starts', () {
      final d = RepertoireDrill([
        chapter('1. e4 c6 2. d4 d5', Side.black),
      ], memory());
      expect(d.phase, RepertoirePhase.playing);
      expect(d.advance()!.san, 'e4');
      expect(d.phase, RepertoirePhase.asking);
    });

    test('known moves play by themselves on the way to a due one', () async {
      final s = memory();
      final c = chapter('1. e4 e5 2. Nf3 Nc6 3. Bc4');
      await s.record(Side.white, c.$1.root.key, ['e2e4'], right: true);
      final d = RepertoireDrill([c], s);
      expect(d.advance()!.san, 'e4');
      expect(d.advance()!.san, 'e5');
      expect(d.phase, RepertoirePhase.asking);
      expect(d.total, 2);
    });

    test('another move of the repertoire is followed', () async {
      final d = RepertoireDrill([
        chapter('1. e4 (1. d4 d5 2. c4) 1... e5 2. Nf3'),
      ], memory());
      await d.play(mv('d2d4'));
      expect(d.answer, RepertoireAnswer.otherMove);
      expect(d.message, contains('first choice is e4'));
      run(d);
      expect(d.line.map((n) => n.san), ['d4', 'd5']);
      expect(d.phase, RepertoirePhase.asking);
    });

    RepertoireDrill judged(RepertoireStore s) => RepertoireDrill(
      [chapter('1. e4 (1. f3? e5) 1... e5 2. Nf3')],
      s,
      book: book,
      evaluate: evals(Chess.initial, {
        'e2e4': 40,
        'g1f3': 30,
        'a2a4': -40,
        'g2g4': -200,
      }, 'e2e4'),
    );

    test(
      'a sound move from outside is named playable and is no miss',
      () async {
        for (final move in ['d2d4', 'g1f3']) {
          final s = memory();
          // Known well already: the place in the schedule must survive.
          for (var i = 0; i < 3; i++) {
            await s.record(
              Side.white,
              Chess.initial.fen.split(' ').take(4).join(' '),
              ['e2e4'],
              right: true,
            );
          }
          now = now.add(const Duration(days: 30));
          final d = judged(s);
          await d.play(mv(move));
          expect(d.answer, RepertoireAnswer.sound, reason: move);
          expect(
            d.message,
            'Playable move, but this repertoire recommends e4.',
          );
          expect((d.missed, d.phase), (0, RepertoirePhase.asking));
          final key = d.node.key;
          await d.play(mv('e2e4'));
          final p = s.progressOf(Side.white, key, ['e2e4'])!;
          expect((p.box, p.streak, s.isDue(p)), (3, 3, false));
        }
      },
    );

    test('a playable move costs nothing at all', () async {
      final s = memory();
      final d = judged(s);
      await d.play(mv('a2a4'));
      expect(d.answer, RepertoireAnswer.playable);
      expect(d.message, isNot(contains('e4')));
      final key = d.node.key;
      expect(s.progressOf(Side.white, key, ['e2e4']), isNull);
      await d.play(mv('e2e4'));
      expect(s.progressOf(Side.white, key, ['e2e4'])!.box, 1);
      expect(d.right, 1);
    });

    test('a mistake is a miss, hides the answer and is asked again', () async {
      final s = memory();
      final d = judged(s);
      final key = d.node.key;
      await d.play(mv('g2g4'));
      expect(d.answer, RepertoireAnswer.mistake);
      expect(d.message, isNot(contains('e4')));
      await d.play(mv('e2e4'));
      expect(s.progressOf(Side.white, key, ['e2e4'])!.box, 0);
      expect(d.done, 0);
      run(d);
      await d.play(mv('g1f3'));
      expect(d.phase, RepertoirePhase.lineDone);
      d.nextLine();
      expect(d.node.key, key);
      await d.play(mv('e2e4'));
      expect(d.done, 2);
      expect(d.missed, 1);
    });

    test(
      'the author\'s ? move is a mistake without asking the engine',
      () async {
        final d = RepertoireDrill([
          chapter('1. e4 (1. f3? e5 2. g4 Qh4#) 1... e5 2. Nf3'),
        ], memory());
        await d.play(mv('f2f3'));
        expect(d.answer, RepertoireAnswer.mistake);
        expect(d.mistake!.$2.replyPv, ['e7e5', 'g2g4', 'd8h4']);
      },
    );

    test('without the engine an unknown move is not judged', () async {
      final d = RepertoireDrill([chapter('1. e4 e5')], memory());
      await d.play(mv('a2a4'));
      expect(d.answer, RepertoireAnswer.unknown);
      expect(d.missed, 0);
    });

    test('hints that give the move away wait for the answer', () async {
      final c = chapter(
        '{ [%cal Ge2e4,Rd2d4] We play e4 here. } 1. e4 { Good. } 1... e5 2. Nf3',
      );
      final d = RepertoireDrill([c], memory());
      expect(d.note, '');
      expect(d.shapes.map((s) => '$s'), ['Rd2d4']);
      expect(d.noteWaits, isTrue);
      await d.play(mv('e2e4'));
      expect(d.note, 'Good.');
    });

    test('asking to see a new move is not a miss', () async {
      final d = RepertoireDrill([chapter('1. e4 e5')], memory());
      expect(d.isNew, isTrue);
      d.reveal();
      expect((d.message, d.missed), ('Play e4.', 0));
      await d.play(mv('e2e4'));
      expect(d.phase, RepertoirePhase.lineDone);
      d.nextLine();
      await d.play(mv('e2e4'));
      d.nextLine();
      expect(d.phase, RepertoirePhase.finished);
    });

    test('castling is recognised however the board sends it', () async {
      for (final uci in ['e1g1', 'e1h1']) {
        final s = memory();
        final c = chapter('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O');
        final d = RepertoireDrill([c], s);
        for (final m in ['e2e4', 'g1f3', 'f1c4', uci]) {
          run(d);
          await d.play(mv(m));
          expect(d.answer, RepertoireAnswer.right, reason: m);
        }
        expect(d.done, 4);
      }
    });
  });
}
