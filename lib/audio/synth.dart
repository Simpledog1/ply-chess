/// Ply's sounds are generated here from simple waveforms (and, for the Board
/// theme's pieces, from one recorded tap), so they need no audio files and
/// work offline.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'sounds.dart';
import 'wood_tap.dart';

const sampleRate = 44100;

/// One note or tap: start time (s), pitch (Hz), length (s), loudness 0–1.
typedef _Hit = (double at, double hz, double len, double amp);

/// What happens in each sound. Right answers rise, wrong ones fall, bigger
/// events are longer.
List<_Hit> _melody(Sfx s) => switch (s) {
  Sfx.move => [(0, 330, 0.09, 0.8)],
  Sfx.capture => [(0, 240, 0.08, 1), (0.028, 470, 0.09, 0.8)],
  Sfx.castle => [(0, 300, 0.08, 0.8), (0.11, 360, 0.09, 0.8)],
  Sfx.promote => [
    (0, 440, 0.12, 0.7),
    (0.08, 554, 0.12, 0.7),
    (0.16, 740, 0.22, 0.8),
  ],
  Sfx.check => [(0, 520, 0.1, 0.85), (0.08, 700, 0.18, 0.95)],
  Sfx.mate => [
    (0, 523, 0.18, 0.9),
    (0.14, 415, 0.18, 0.9),
    (0.28, 262, 0.5, 1),
  ],
  Sfx.draw => [(0, 370, 0.18, 0.7), (0.2, 370, 0.3, 0.6)],
  Sfx.correct => [(0, 587, 0.1, 0.65), (0.075, 880, 0.2, 0.75)],
  Sfx.wrong => [(0, 233, 0.14, 0.7), (0.12, 175, 0.26, 0.7)],
  Sfx.hint => [(0, 988, 0.16, 0.35)],
  Sfx.solved => [
    (0, 523, 0.14, 0.7),
    (0.09, 659, 0.14, 0.7),
    (0.18, 784, 0.14, 0.75),
    (0.27, 1047, 0.42, 0.85),
  ],
};

/// Piece sounds are taps in the board themes, not tones.
bool _isPieceSound(Sfx s) => s.category == SoundCategory.moves;

double _wave(SoundTheme theme, double hz, double t, double len) {
  final phase = 2 * math.pi * hz * t;
  switch (theme) {
    case SoundTheme.board:
      // Alerts and puzzle cues: a soft mallet on wood.
      return (math.sin(phase) + 0.2 * math.sin(4 * phase) * math.exp(-t * 20)) *
          math.exp(-t * 13);
    case SoundTheme.classic:
      return (math.sin(phase) + 0.35 * math.sin(2.7 * phase)) *
          math.exp(-t * 22);
    case SoundTheme.wooden:
      return (math.sin(phase * 0.7) + 0.18 * math.sin(1.9 * phase)) *
          math.exp(-t * 26);
    case SoundTheme.electronic:
      return math.sin(phase) * math.exp(-t * 16);
    case SoundTheme.piano:
      return (math.sin(phase) +
              0.5 * math.sin(2 * phase) * math.exp(-t * 6) +
              0.25 * math.sin(3 * phase) * math.exp(-t * 10)) *
          math.exp(-t * 7);
    case SoundTheme.retro:
      return (math.sin(phase) >= 0 ? 0.5 : -0.5) * (t < len * 0.8 ? 1 : 0.3);
    case SoundTheme.futuristic:
      // A downward glide with a touch of frequency modulation.
      final glide = 2 * math.pi * hz * (t * 1.5 - t * t / (len * 2));
      return math.sin(glide + 2.2 * math.sin(glide * 1.5)) * math.exp(-t * 11);
  }
}

/// When the recorded tap lands (seconds) and how loud, for each piece sound.
const _taps = <Sfx, List<(double, double)>>{
  Sfx.move: [(0, 1)],
  Sfx.capture: [(0, 1), (0.035, 0.8)],
  Sfx.castle: [(0, 0.85), (0.11, 1)],
  Sfx.promote: [(0, 0.7), (0.07, 0.85), (0.14, 1)],
};

Float64List _recorded(List<(double, double)> taps) {
  final tap = base64Decode(woodTap).buffer.asInt16List();
  final out = Float64List((taps.last.$1 * sampleRate).round() + tap.length);
  for (final (at, amp) in taps) {
    final start = (at * sampleRate).round();
    for (var i = 0; i < tap.length; i++) {
      out[start + i] += tap[i] / 32768 * amp;
    }
  }
  final peak = out.fold(0.0, (m, v) => math.max(m, v.abs()));
  for (var i = 0; i < out.length; i++) {
    out[i] *= 0.85 / peak;
  }
  return out;
}

/// The samples of [sfx] in [theme], each between −1 and 1.
Float64List synthesize(SoundTheme theme, Sfx sfx) {
  if (theme == SoundTheme.board && _isPieceSound(sfx)) {
    return _recorded(_taps[sfx]!);
  }
  final hits = _melody(sfx);
  final end = hits.map((h) => h.$1 + h.$3).reduce(math.max) + 0.03;
  final out = Float64List((end * sampleRate).round());
  final noise = math.Random(sfx.index * 31 + theme.index);
  final woody =
      (theme == SoundTheme.classic || theme == SoundTheme.wooden) &&
      _isPieceSound(sfx);
  for (final (at, hz, len, amp) in hits) {
    final start = (at * sampleRate).round();
    final count = (len * sampleRate).round();
    var low = 0.0;
    for (var i = 0; i < count && start + i < out.length; i++) {
      final t = i / sampleRate;
      var v = _wave(theme, hz, t, len);
      if (woody) {
        // The click of wood on wood: a very short burst of dull noise.
        final cut = theme == SoundTheme.classic ? 0.45 : 0.2;
        low += cut * (noise.nextDouble() * 2 - 1 - low);
        v = v * 0.55 + low * 2.2 * math.exp(-t * 130);
      }
      // Fade the first and last millisecond so nothing clicks.
      final edge = math.min(1.0, math.min(i, count - i) / 44);
      out[start + i] += v * amp * edge;
    }
  }
  var peak = 0.0;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  // Same loudest point for every theme, quieter for subtle cues.
  final top = hits.map((h) => h.$4).reduce(math.max) * 0.85;
  if (peak > 0) {
    for (var i = 0; i < out.length; i++) {
      out[i] *= top / peak;
    }
  }
  return out;
}

/// [synthesize] as a 16-bit mono WAV file.
Uint8List wavFor(SoundTheme theme, Sfx sfx) {
  final samples = synthesize(theme, sfx);
  final data = samples.length * 2;
  final bytes = ByteData(44 + data);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  bytes.setUint32(4, 36 + data, Endian.little);
  text(8, 'WAVEfmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little); // PCM
  bytes.setUint16(22, 1, Endian.little); // mono
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  text(36, 'data');
  bytes.setUint32(40, data, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    bytes.setInt16(44 + i * 2, (samples[i] * 32767).round(), Endian.little);
  }
  return bytes.buffer.asUint8List();
}
