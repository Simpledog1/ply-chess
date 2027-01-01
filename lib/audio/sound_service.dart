import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../storage/settings.dart';
import 'recorded.dart';
import 'sounds.dart';
import 'synth.dart';

/// The audio engine behind [SoundService]; tests use a fake.
abstract interface class AudioBackend {
  /// Loads a WAV and returns a handle for [play].
  Future<Object> load(String name, Uint8List wav);

  /// Plays a loaded sound at [speed], fading out the one still playing.
  void play(Object sound, double volume, {double speed = 1});
}

/// Low-latency playback through SoLoud.
class SoloudBackend implements AudioBackend {
  Future<void>? _ready;
  SoundHandle? _playing;

  /// How fast an interrupted sound fades: quick, but without a click.
  static const _fade = Duration(milliseconds: 12);

  /// Starts the engine once. A failed start (no device yet, device busy or
  /// switching) is not remembered, so the next sound tries again instead of
  /// staying silent until the app restarts.
  Future<void> _init() {
    if (SoLoud.instance.isInitialized) return Future.value();
    // A 1024-sample buffer is 23 ms of delay (the default is twice that).
    return _ready ??= SoLoud.instance
        .init(bufferSize: 1024)
        .then((_) {
          // By default the output device stops after 0.5 s of silence, so
          // almost every move would wait for it to start again.
          SoLoud.instance.setAudioDeviceIdleTimeout(const Duration(minutes: 2));
        })
        .catchError((Object e) {
          debugPrint('kiv audio: engine start failed: $e');
          _ready = null;
          throw e;
        });
  }

  @override
  Future<Object> load(String name, Uint8List wav) async {
    await _init();
    return SoLoud.instance.loadMem(name, wav);
  }

  @override
  void play(Object sound, double volume, {double speed = 1}) {
    final old = _playing;
    if (old != null) {
      try {
        SoLoud.instance.fadeVolume(old, 0, _fade);
        SoLoud.instance.scheduleStop(old, _fade);
      } catch (_) {} // already finished
    }
    final handle = SoLoud.instance.play(sound as AudioSource, volume: volume);
    if (speed != 1) SoLoud.instance.setRelativePlaySpeed(handle, speed);
    _playing = handle;
  }
}

/// The one place kiv plays sounds. Honours the settings, never overlaps or
/// doubles a sound, and stays silent (never throws) if audio fails.
class SoundService {
  SoundService(
    this.settings,
    this.backend, {
    DateTime Function()? clock,
    this.assets,
  }) : _now = clock ?? DateTime.now;

  final Settings settings;
  final AudioBackend backend;
  final DateTime Function() _now;

  /// Where the recorded themes are read from; the app's own files if null.
  final AssetBundle? assets;

  /// Every sound loaded so far, by its name.
  final _loaded = <String, Future<Object>>{};

  /// The recording used last, so the next one is another.
  final _lastTake = <Sfx, int>{};
  final _random = Random();
  (Sfx, Sfx?)? _last;
  DateTime? _lastAt;
  int _request = 0;

  /// The same sound twice within this time is one event reported twice.
  static const dedupe = Duration(milliseconds: 60);

  /// Plays [sfx]; with [after], that sound first and [sfx] right behind it
  /// (see [mixPair]). A muted category drops out of the pair.
  Future<void> play(Sfx sfx, {Sfx? after}) async {
    if (!settings.soundOn) return;
    bool heard(Sfx s) => !settings.mutedSounds.contains(s.category);
    if (after != null && !heard(after)) after = null;
    if (!heard(sfx)) {
      if (after == null) return;
      sfx = after;
      after = null;
    }
    final now = _now();
    if ((sfx, after) == _last && now.difference(_lastAt!) < dedupe) return;
    _last = (sfx, after);
    _lastAt = now;
    await _emit(settings.soundTheme, sfx, after);
  }

  /// Plays [sfx] of [theme] from Settings, even for a muted category.
  Future<void> preview(SoundTheme theme, Sfx sfx) async {
    if (settings.soundOn) await _emit(theme, sfx, null);
  }

  /// Builds and loads the current theme's sounds ahead of time, so the first
  /// move of each kind is not late.
  Future<void> preload() async {
    if (!settings.soundOn) return;
    final theme = settings.soundTheme;
    try {
      for (final sfx in Sfx.values) {
        for (var take = 0; take < takesOf(theme, sfx); take++) {
          await _load(theme, sfx, take, null, 0);
        }
      }
    } catch (e) {
      // No device yet, or no file: each sound loads when first played.
      debugPrint('kiv audio: could not preload: $e');
    }
  }

  /// The next recording of [sfx]: any but the last one.
  int _take(SoundTheme theme, Sfx sfx) {
    final takes = takesOf(theme, sfx);
    if (takes == 1) return 0;
    final last = _lastTake[sfx];
    final take = last == null || last >= takes
        ? _random.nextInt(takes)
        : (last + 1 + _random.nextInt(takes - 1)) % takes;
    return _lastTake[sfx] = take;
  }

  Future<Object> _load(
    SoundTheme theme,
    Sfx sfx,
    int take,
    Sfx? after,
    int afterTake,
  ) async {
    String part(Sfx s, int t) =>
        takesOf(theme, s) == 1 ? s.name : '${s.name}${t + 1}';
    final lead = after == null ? '' : '${part(after, afterTake)}+';
    final name = '${theme.name}_$lead${part(sfx, take)}.wav';
    try {
      return await _loaded.putIfAbsent(name, () async {
        // A missing recording throws, and [_emit] stays silent: nothing is
        // ever made up in its place.
        if (after == null) {
          return backend.load(name, await _wav(theme, sfx, take));
        }
        if (!isRecorded(theme, after) && !isRecorded(theme, sfx)) {
          return backend.load(name, boardWav(sfx, after: after));
        }
        final lead = await _wav(theme, after, afterTake);
        return backend.load(
          name,
          joinWavs(lead, await _wav(theme, sfx, take), sfx),
        );
      });
    } catch (_) {
      _loaded.remove(name); // try again next time
      rethrow;
    }
  }

  Future<Uint8List> _wav(SoundTheme theme, Sfx sfx, int take) async {
    if (!isRecorded(theme, sfx)) return boardWav(sfx);
    return Uint8List.sublistView(
      await (assets ?? rootBundle).load(soundAsset(theme, sfx, take)),
    );
  }

  Future<void> _emit(SoundTheme theme, Sfx sfx, Sfx? after) async {
    final request = ++_request;
    try {
      final sound = await _load(
        theme,
        sfx,
        _take(theme, sfx),
        after,
        after == null ? 0 : _take(theme, after),
      );
      // A newer sound was asked for while this one loaded: skip it.
      if (request != _request || !settings.soundOn) return;
      // No two pieces land quite alike: up to 3% faster or slower, so long
      // games don't machine-gun one sample. Signals stay in tune, and the
      // recorded themes have several real takes instead.
      final vary =
          theme == SoundTheme.board &&
          after == null &&
          (sfx == Sfx.move || sfx == Sfx.capture || sfx == Sfx.castle);
      backend.play(
        sound,
        settings.soundVolume * settings.effectVolume,
        speed: vary ? 0.97 + _random.nextDouble() * 0.06 : 1,
      );
    } catch (e) {
      // No audio device or a failed load: stay silent.
      debugPrint('kiv audio: could not play ${sfx.name}: $e');
    }
  }
}
