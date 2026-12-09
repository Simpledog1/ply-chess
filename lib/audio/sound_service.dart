import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../storage/settings.dart';
import 'sounds.dart';
import 'synth.dart';

/// The audio engine behind [SoundService]; tests use a fake.
abstract interface class AudioBackend {
  /// Loads a WAV and returns a handle for [play].
  Future<Object> load(String name, Uint8List wav);

  /// Plays a loaded sound, cutting off the one still playing.
  void play(Object sound, double volume);
}

/// Low-latency playback through SoLoud.
class SoloudBackend implements AudioBackend {
  Future<void>? _ready;
  SoundHandle? _playing;

  /// Starts the engine once. A failed start (no device yet, device busy or
  /// switching) is not remembered, so the next sound tries again instead of
  /// staying silent until the app restarts.
  Future<void> _init() {
    if (SoLoud.instance.isInitialized) return Future.value();
    return _ready ??= SoLoud.instance.init().catchError((Object e) {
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
  void play(Object sound, double volume) {
    final old = _playing;
    if (old != null) {
      try {
        SoLoud.instance.stop(old);
      } catch (_) {} // already finished
    }
    _playing = SoLoud.instance.play(sound as AudioSource, volume: volume);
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

  final _loaded = <(SoundTheme, Sfx), Future<Object>>{};
  Sfx? _last;
  DateTime? _lastAt;
  int _request = 0;

  /// The same sound twice within this time is one event reported twice.
  static const dedupe = Duration(milliseconds: 60);

  Future<void> play(Sfx sfx) async {
    if (!settings.soundOn || settings.mutedSounds.contains(sfx.category)) {
      return;
    }
    final now = _now();
    if (sfx == _last && now.difference(_lastAt!) < dedupe) return;
    _last = sfx;
    _lastAt = now;
    await _emit(settings.soundTheme, sfx);
  }

  /// Plays [sfx] of [theme] from Settings, even for a muted category.
  Future<void> preview(SoundTheme theme, Sfx sfx) async {
    if (settings.soundOn) await _emit(theme, sfx);
  }

  Future<void> _emit(SoundTheme theme, Sfx sfx) async {
    final request = ++_request;
    try {
      final sound = await _loaded.putIfAbsent(
        (theme, sfx),
        () => backend.load('${theme.name}_${sfx.name}.wav', wavFor(theme, sfx)),
      );
      // A newer sound was asked for while this one loaded: skip it.
      if (request != _request || !settings.soundOn) return;
      backend.play(sound, settings.soundVolume * settings.effectVolume);
    } catch (e) {
      // No audio device or a failed load: stay silent, try again next time.
      debugPrint('Ply audio: could not play ${sfx.name}: $e');
      _loaded.remove((theme, sfx));
    }
  }
}
