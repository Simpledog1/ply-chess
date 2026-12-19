import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../storage/settings.dart';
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
          debugPrint('Ply audio: engine start failed: $e');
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

/// The one place Ply plays sounds. Honours the settings, never overlaps or
/// doubles a sound, and stays silent (never throws) if audio fails.
class SoundService {
  SoundService(this.settings, this.backend, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final Settings settings;
  final AudioBackend backend;
  final DateTime Function() _now;

  final _loaded = <(SoundTheme, Sfx, Sfx?), Future<Object>>{};
  final _random = Random();
  (Sfx, Sfx?)? _last;
  DateTime? _lastAt;
  int _request = 0;

  /// The same sound twice within this time is one event reported twice.
  static const dedupe = Duration(milliseconds: 60);

  /// Plays [sfx]; with [after], that sound first and [sfx] right behind it
  /// (see [synthesize]). A muted category drops out of the pair.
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
    for (final sfx in Sfx.values) {
      try {
        await _load(theme, sfx, null);
      } catch (e) {
        debugPrint('Ply audio: could not preload: $e');
        return; // no device yet: each sound loads when first played
      }
    }
  }

  Future<Object> _load(SoundTheme theme, Sfx sfx, Sfx? after) async {
    final key = (theme, sfx, after);
    try {
      return await _loaded.putIfAbsent(key, () {
        final lead = after == null ? '' : '${after.name}+';
        return backend.load(
          '${theme.name}_$lead${sfx.name}.wav',
          wavFor(theme, sfx, after: after),
        );
      });
    } catch (_) {
      _loaded.remove(key); // try again next time
      rethrow;
    }
  }

  Future<void> _emit(SoundTheme theme, Sfx sfx, Sfx? after) async {
    final request = ++_request;
    try {
      final sound = await _load(theme, sfx, after);
      // A newer sound was asked for while this one loaded: skip it.
      if (request != _request || !settings.soundOn) return;
      // No two pieces land quite alike: up to 3% faster or slower, so long
      // games don't machine-gun one sample. Signals stay in tune.
      final vary =
          after == null &&
          (sfx == Sfx.move || sfx == Sfx.capture || sfx == Sfx.castle);
      backend.play(
        sound,
        settings.soundVolume * settings.effectVolume,
        speed: vary ? 0.97 + _random.nextDouble() * 0.06 : 1,
      );
    } catch (e) {
      // No audio device or a failed load: stay silent.
      debugPrint('Ply audio: could not play ${sfx.name}: $e');
    }
  }
}
