// Settings → Sound: every theme can be heard, event by event, before it is
// chosen, and the cards fit a phone with large text.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/ui/sound_settings.dart';

import 'no_engine.dart';
import 'real_fonts.dart';
import 'sound_test.dart' show DiskAssets, FakeAudio;

void main() {
  setUpAll(loadRealFonts);

  for (final (name, size, scale) in [
    ('a window', const Size(1000, 1100), 1.0),
    ('a phone at twice the text size', const Size(390, 2600), 2.0),
  ]) {
    testWidgets('every theme previews all its sounds on $name', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final dir = Directory.systemTemp.createTempSync('kiv_preview');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = Settings(dir);
      final audio = FakeAudio();
      final engine = noEngine();
      final store = GameStore(dir);
      final key = GlobalKey();
      await t.pumpWidget(
        Services(
          store: store,
          settings: settings,
          engine: engine,
          analysis: AnalysisController(
            engine: engine,
            store: store,
            settings: settings,
          ),
          browser: GamesBrowser(settings: settings),
          training: TrainingController(
            catalogue: PuzzleCatalogue(dir),
            store: TrainingStore(dir),
          ),
          sound: SoundService(settings, audio, assets: DiskAssets()),
          tab: ValueNotifier(settingsTab),
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: plyTheme(Brightness.dark),
              home: const Scaffold(
                body: SingleChildScrollView(child: SoundSettings()),
              ),
            ),
          ),
        ),
      );
      Future<void> shot(String file) async {
        final out = Platform.environment['SHOTS'];
        if (out == null) return;
        await t.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$file-$scale.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await shot('cards');
      Future<void> press(Finder button, SoundTheme theme, Sfx sfx) async {
        final before = audio.played.length;
        await t.tap(button);
        // The file is read in real time, its result handled on a frame.
        for (var i = 0; i < 100 && audio.played.length == before; i++) {
          await t.pump();
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        await t.pumpAndSettle();
        expect(
          audio.played.last.$1,
          matches('^${theme.name}_${sfx.name}[1-4]?\\.wav\$'),
        );
        expect(audio.played, hasLength(before + 1));
      }

      for (final (i, theme) in SoundTheme.values.indexed) {
        for (final (label, sfx) in const [
          ('Move', Sfx.move),
          ('Capture', Sfx.capture),
          ('Check', Sfx.check),
          ('Solved', Sfx.solved),
        ]) {
          await press(find.widgetWithText(TextButton, label).at(i), theme, sfx);
        }
        await t.tap(find.byKey(Key('more-sounds-${theme.name}')));
        await t.pumpAndSettle();
        if (theme == SoundTheme.stone) await shot('more');
        for (final (label, sfx) in const [
          ('Castling', Sfx.castle),
          ('Promotion', Sfx.promote),
          ('Checkmate', Sfx.mate),
          ('Draw', Sfx.draw),
          ('Right move', Sfx.correct),
          ('Wrong move', Sfx.wrong),
          ('Hint', Sfx.hint),
          ('Cycle complete', Sfx.cycle),
        ]) {
          await press(find.widgetWithText(MenuItemButton, label), theme, sfx);
        }
        await t.tap(find.byKey(Key('more-sounds-${theme.name}')));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }
}
