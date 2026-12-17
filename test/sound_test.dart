// Sounds: which sound each chess event makes, the generated audio, and the
// service (settings, no overlap or doubles, failures, persistence).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/audio/synth.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';

class FakeAudio implements AudioBackend {
  final played = <(String, double)>[];
  final loaded = <String>[];
  bool fail = false;

  @override
  Future<Object> load(String name, Uint8List wav) async {
    if (fail) throw StateError('no audio device');
    loaded.add(name);
    return name;
  }

  @override
  void play(Object sound, double volume) =>
      played.add((sound as String, volume));

  List<String> get names => [
    for (final p in played) p.$1.split('_').last.replaceAll('.wav', ''),
  ];
}

Sfx soundOf(String fen, String uci) =>
    moveSound(Chess.fromSetup(Setup.parseFen(fen)), Move.parse(uci)!);

void main() {
  late Directory dir;
  late Settings settings;
  late FakeAudio audio;
  var now = DateTime(2026);
  late SoundService sound;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_sound');
    settings = Settings(dir);
    audio = FakeAudio();
    now = DateTime(2026);
    sound = SoundService(
      settings,
      audio,
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('each chess event has its own sound', () {
    final start = Chess.initial.fen;
    expect(soundOf(start, 'e2e4'), Sfx.move);
    expect(soundOf('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1', 'e4d5'), Sfx.capture);
    // En passant.
    expect(soundOf('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2', 'e5d6'), Sfx.capture);
    // Castling, written either way.
    const castles = '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1';
    expect(soundOf(castles, 'e1g1'), Sfx.castle);
    expect(soundOf(castles, 'e1h1'), Sfx.castle);
    expect(soundOf(castles, 'e1a1'), Sfx.castle);
    expect(soundOf('8/P6k/8/8/8/8/8/4K3 w - - 0 1', 'a7a8q'), Sfx.promote);
    expect(soundOf('4k3/8/8/8/8/8/8/R3K3 w - - 0 1', 'a1a8'), Sfx.check);
    expect(soundOf('6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1', 'a1a8'), Sfx.mate);
    expect(soundOf('7k/8/5K2/8/6Q1/8/8/8 w - - 0 1', 'g4g6'), Sfx.draw);
  });

  test('every theme makes a short, audible, distinct WAV per sound', () {
    final seen = <String>{};
    for (final theme in SoundTheme.values) {
      for (final sfx in Sfx.values) {
        final wav = wavFor(theme, sfx);
        expect(String.fromCharCodes(wav, 0, 4), 'RIFF');
        final s = synthesize(theme, sfx);
        final peak = s.fold(0.0, (m, v) => v.abs() > m ? v.abs() : m);
        expect(peak, inInclusiveRange(0.2, 0.9), reason: '$theme $sfx');
        expect(s.length / sampleRate, lessThan(1.0), reason: '$theme $sfx');
        seen.add('${wav.length} ${wav.skip(44).take(4000).join()}');
      }
    }
    expect(seen.length, SoundTheme.values.length * Sfx.values.length);
  });

  test('the Board theme check starts like a move, then rings', () {
    final check = synthesize(SoundTheme.board, Sfx.check);
    final move = synthesize(SoundTheme.board, Sfx.move);
    double peak(Float64List a) =>
        a.fold(0.0, (m, v) => v.abs() > m ? v.abs() : m);
    // As loud as a move, and it begins with the very same tap.
    expect(peak(check), closeTo(peak(move), 0.001));
    final n = sampleRate * 40 ~/ 1000;
    var dot = 0.0, a = 0.0, b = 0.0;
    for (var i = 0; i < n; i++) {
      dot += check[i] * move[i];
      a += check[i] * check[i];
      b += move[i] * move[i];
    }
    expect(dot / math.sqrt(a * b), greaterThan(0.99));
    // Unlike a move or a capture, most of it is the ring after the tap.
    double late(Float64List s) {
      final from = sampleRate * 60 ~/ 1000;
      double sum(int a, int b) =>
          s.sublist(a, b).fold(0.0, (e, v) => e + v * v);
      return sum(from, s.length) / sum(0, s.length);
    }

    expect(late(check), greaterThan(0.5));
    expect(late(synthesize(SoundTheme.board, Sfx.capture)), lessThan(0.2));
    expect(check.length, greaterThan(sampleRate * 3 ~/ 10));
    // The other themes keep their tones.
    expect(
      synthesize(SoundTheme.piano, Sfx.check).length,
      greaterThan(sampleRate ~/ 5),
    );
  });

  test(
    'a removed sound theme in an old settings file falls back to Board',
    () async {
      File('${dir.path}/settings.json')
          .writeAsStringSync('{"soundTheme":"wooden"}');
      final old = Settings(dir);
      await old.load();
      expect(old.soundTheme, SoundTheme.board);
    },
  );

  test('volume, theme and the master and category switches apply', () async {
    settings.soundVolume = 0.5;
    settings.effectVolume = 0.5;
    await sound.play(Sfx.move);
    expect(audio.played.single, ('board_move.wav', 0.25));
    settings.soundTheme = SoundTheme.retro;
    await sound.play(Sfx.move);
    expect(audio.played.last.$1, 'retro_move.wav');
    settings.mutedSounds = {SoundCategory.moves};
    await sound.play(Sfx.capture);
    await sound.play(Sfx.check); // a different category still plays
    expect(audio.names.last, 'check');
    final before = audio.played.length;
    settings.soundOn = false;
    for (final s in Sfx.values) {
      await sound.play(s);
      await sound.preview(SoundTheme.piano, s);
    }
    expect(audio.played.length, before);
  });

  test('one event is not played twice, and loads are reused', () async {
    final fixed = SoundService(settings, audio, clock: () => DateTime(2026));
    await fixed.play(Sfx.move);
    await fixed.play(Sfx.move);
    expect(audio.played, hasLength(1));
    await sound.play(Sfx.move);
    await sound.play(Sfx.move);
    expect(audio.loaded.where((n) => n == 'board_move.wav'), hasLength(2));
  });

  test('rapid sounds: only the newest of a pending batch plays', () async {
    final a = sound.play(Sfx.move);
    final b = sound.play(Sfx.capture);
    await Future.wait([a, b]);
    expect(audio.names, ['capture']);
  });

  test('a failing audio device stays silent and recovers', () async {
    audio.fail = true;
    await sound.play(Sfx.move);
    expect(audio.played, isEmpty);
    audio.fail = false;
    await sound.play(Sfx.move);
    expect(audio.names, ['move']);
  });

  test('sound settings survive a restart', () async {
    await settings.update((s) {
      s.soundOn = false;
      s.soundVolume = 0.3;
      s.soundTheme = SoundTheme.piano;
      s.mutedSounds = {SoundCategory.alerts};
    });
    final again = Settings(dir);
    await again.load();
    expect(again.soundOn, isFalse);
    expect(again.soundVolume, 0.3);
    expect(again.soundTheme, SoundTheme.piano);
    expect(again.mutedSounds, {SoundCategory.alerts});
  });

  test('stepping through history and board moves each sound once', () async {
    final a = AnalysisController(
      engine: EngineService(),
      store: GameStore(dir),
      settings: settings,
      sound: sound,
    );
    a.load(ChessGame.fromPgn('1. e4 d5'));
    a.goTo(2);
    await pumpEventQueue();
    expect(audio.names, ['move']);
    a.userMove(Move.parse('e4d5')!);
    await pumpEventQueue();
    expect(audio.names, ['move', 'capture']);
    a.dispose();
  });

  test('puzzle sounds: wrong once, correct, reply, hint, solved', () async {
    final catalogue = PuzzleCatalogue(dir);
    await catalogue.load(
      starterCsv:
          'PuzzleId,FEN\n'
          '00sHx,q3k1nr/1pp1nQpp/3p4/1P2p3/4P3/B1PP1b2/B5PP/5K2 b k - 0 17,'
          'e8d7 a2e6 d7d8 f7f8,1760,80,83,72,mate mateIn2,u,\n',
    );
    final t = TrainingController(
      catalogue: catalogue,
      store: TrainingStore(dir),
      sound: sound,
      replyDelay: const Duration(milliseconds: 5),
      wrongDelay: const Duration(milliseconds: 5),
    );
    await t.createProfile(source: RatingSource.lichess, rating: 1760);
    expect(t.nextCalibration(), isTrue);
    // Until the feedback has finished playing, however slow the machine.
    Future<void> wait() async {
      do {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      } while (t.session!.busy);
    }

    t.hint();
    await wait();
    t.play(Move.parse('a3b4')!);
    t.play(Move.parse('a3b4')!); // ignored while the wrong move shows
    await wait();
    t.play(Move.parse('a2e6')!);
    await wait();
    t.play(Move.parse('f7f8')!);
    await wait();
    // The reply e8-d8 is an ordinary move out of check.
    expect(audio.names, ['hint', 'wrong', 'correct', 'move', 'solved']);
    // Let the attempt reach the disk before the folder is removed.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
}
