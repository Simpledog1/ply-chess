/// Ply's sounds are generated here, so they need no audio files and work
/// offline. The default Board theme is "wood and mallet": pieces, check,
/// promotion and checkmate are made from a cleaned-up recording of a real
/// wooden tap; the draw and puzzle cues are a soft struck wooden bar in one
/// key, D major.
/// Every sound of every theme is then set to a measured loudness.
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

double _wave(SoundTheme theme, double hz, double t, double len) {
  final phase = 2 * math.pi * hz * t;
  switch (theme) {
    case SoundTheme.board:
      throw StateError('the Board theme is built by _board');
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

Float64List _tones(SoundTheme theme, Sfx sfx) {
  final hits = _melody(sfx);
  final end = hits.map((h) => h.$1 + h.$3).reduce(math.max) + 0.03;
  final out = Float64List((end * sampleRate).round());
  for (final (at, hz, len, amp) in hits) {
    final start = (at * sampleRate).round();
    final count = (len * sampleRate).round();
    for (var i = 0; i < count && start + i < out.length; i++) {
      final t = i / sampleRate;
      final v = _wave(theme, hz, t, len);
      // Fade the first millisecond and the last eight so nothing clicks.
      final edge = math.min(1.0, math.min(i / 44, (count - i) / 353));
      out[start + i] += v * amp * edge;
    }
  }
  return out;
}

// ---- Board theme: wood and mallet -----------------------------------------

/// The recorded tap from its first audible sample (the file has 20 ms of
/// near silence first, which would be heard as lag), scaled to a peak of 1.
final Float64List _woodTap = () {
  final raw = base64Decode(woodTap).buffer.asInt16List();
  final peak = raw.fold(0, (m, v) => math.max(m, v.abs()));
  final onset = raw.indexWhere((v) => v.abs() > peak * 0.08);
  return Float64List.fromList([
    for (var i = math.max(0, onset - 22); i < raw.length; i++) raw[i] / peak,
  ]);
}();

/// A second-order Butterworth high-pass: takes the rumble out of the tap.
Float64List _highPass(Float64List x, double hz) {
  final w = 2 * math.pi * hz / sampleRate;
  final alpha = math.sin(w) / math.sqrt2;
  final c = math.cos(w), a0 = 1 + alpha;
  return _biquad(
    x,
    (1 + c) / 2 / a0,
    -(1 + c) / a0,
    (1 + c) / 2 / a0,
    -2 * c / a0,
    (1 - alpha) / a0,
  );
}

Float64List _biquad(
  Float64List x,
  double b0,
  double b1,
  double b2,
  double a1,
  double a2,
) {
  final y = Float64List(x.length);
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1;
    x1 = x[i];
    y2 = y1;
    y1 = v;
    y[i] = v;
  }
  return y;
}

/// Mixes the tap into [out] at [at] seconds, played [pitch] times as fast,
/// and dies away with time constant [decay] after its first 6 ms (which
/// removes the hiss the recording ends in).
void _tap(
  Float64List out,
  double at, {
  double pitch = 1,
  double amp = 1,
  double highPass = 160,
  double decay = 0.02,
}) {
  final tap = _highPass(_woodTap, highPass);
  final start = (at * sampleRate).round();
  for (var i = 0; start + i < out.length; i++) {
    final x = i * pitch;
    final j = x.floor();
    if (j + 1 >= tap.length) return;
    final t = i / sampleRate;
    out[start + i] +=
        (tap[j] + (tap[j + 1] - tap[j]) * (x - j)) *
        amp *
        math.exp(-math.max(0.0, t - 0.006) / decay) *
        math.min(1.0, (i + 1) / 12);
  }
}

/// A damped sine: one resonance of the board or of a wooden bar.
void _mode(
  Float64List out,
  double at,
  double hz,
  double amp,
  double tau, {
  double attack = 0.001,
}) {
  final start = (at * sampleRate).round();
  final count = (tau * 7 * sampleRate).round();
  for (var i = 0; i < count && start + i < out.length; i++) {
    final t = i / sampleRate;
    out[start + i] +=
        amp *
        math.sin(2 * math.pi * hz * t) *
        math.exp(-t / tau) *
        math.min(1.0, t / attack);
  }
}

/// A piece set down: the tap, plus the low knock of the board under it.
void _knock(Float64List out, double at, {double pitch = 1, double amp = 1}) {
  _tap(out, at, pitch: pitch, amp: amp);
  _mode(out, at, 185 * pitch, 0.22 * amp, 0.018);
  _mode(out, at, 430 * pitch, 0.14 * amp, 0.012);
}

/// The wood ringing at [hz] when the tap strikes it: unlike [_mode] it keeps
/// the grain of the recording, so it does not sound like a tone.
void _ring(
  Float64List out,
  double at,
  double hz,
  double amp,
  double tau, {
  double pitch = 1,
}) {
  final hit = Float64List((0.006 * sampleRate).round());
  _tap(hit, 0, pitch: pitch);
  final r = math.exp(-1 / (tau * sampleRate));
  final b = 2 * r * math.cos(2 * math.pi * hz / sampleRate);
  final y = Float64List((tau * 7 * sampleRate).round());
  var y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < y.length; i++) {
    final v = (i < hit.length ? hit[i] : 0) + b * y1 - r * r * y2;
    y2 = y1;
    y1 = v;
    y[i] = v;
  }
  final peak = _peak(y);
  final start = (at * sampleRate).round();
  for (var i = 0; i < y.length && start + i < out.length; i++) {
    out[start + i] += y[i] / peak * amp;
  }
}

/// [_knock] with the board ringing from the recording itself; [weight] is how
/// much of the board is heard.
void _woodKnock(
  Float64List out,
  double at, {
  double pitch = 1,
  double amp = 1,
  double weight = 1,
}) {
  _tap(out, at, pitch: pitch, amp: amp);
  _ring(out, at, 185 * pitch, 0.25 * amp * weight, 0.018);
  _ring(out, at, 430 * pitch, 0.16 * amp * weight, 0.012);
}

/// A soft mallet on a wooden bar. The upper partials (tuned as on a marimba)
/// give the strike and are gone quickly; [bright] 0 mutes them.
void _mallet(
  Float64List out,
  double at,
  double hz,
  double amp,
  double tau, {
  double bright = 1,
}) {
  _mode(out, at, hz, amp, tau, attack: 0.003);
  _mode(out, at, hz * 3.93, 0.2 * amp * bright, tau / 4);
  _mode(out, at, hz * 9.2, 0.05 * amp * bright, tau / 10);
}

// Pitches, Hz (equal temperament).
const _c4 = 261.63, _e4 = 329.63, _a4 = 440.0;
const _d5 = 587.33, _fs5 = 739.99, _a5 = 880.0, _d6 = 1174.66;

Float64List _board(Sfx sfx) {
  Float64List buffer(double seconds) =>
      Float64List((seconds * sampleRate).round());
  switch (sfx) {
    case Sfx.move:
      final out = buffer(0.13);
      _knock(out, 0);
      return out;
    case Sfx.capture:
      // Wood strikes wood (high and dry), then the taker lands, heavier.
      final out = buffer(0.19);
      _tap(out, 0, pitch: 1.55, amp: 0.7, highPass: 900, decay: 0.01);
      _tap(out, 0.018, pitch: 0.82, decay: 0.028);
      _mode(out, 0.018, 172, 0.3, 0.022);
      _mode(out, 0.018, 320, 0.22, 0.018);
      return out;
    case Sfx.castle:
      // King, then rook.
      final out = buffer(0.26);
      _knock(out, 0, pitch: 0.92);
      _knock(out, 0.125, pitch: 1.1, amp: 0.85);
      return out;
    case Sfx.promote:
      // A swap: the pawn lifts, the queen lands firmly and settles.
      final out = buffer(0.36);
      _tap(out, 0, pitch: 1.7, amp: 0.3, highPass: 700, decay: 0.008);
      _woodKnock(out, 0.095, pitch: 0.82, weight: 1.8);
      _ring(out, 0.095, 640, 0.25, 0.045);
      _tap(out, 0.165, pitch: 1.1, amp: 0.18, decay: 0.01);
      return out;
    case Sfx.check:
      // The piece strikes hard and the wood rings for a moment.
      final out = buffer(0.36);
      _tap(out, 0, pitch: 1.5, amp: 0.7, highPass: 900, decay: 0.008);
      _woodKnock(out, 0.008, pitch: 1.08);
      _ring(out, 0.008, 1150, 0.45, 0.04);
      _ring(out, 0.008, 1720, 0.2, 0.025);
      return out;
    case Sfx.mate:
      // The king topples: a firm move, then it falls and rattles to rest.
      final out = buffer(0.98);
      _woodKnock(out, 0, pitch: 0.95);
      const gaps = [0.135, 0.105, 0.08, 0.062, 0.048, 0.037, 0.03, 0.025];
      var at = 0.24;
      for (final (i, gap) in gaps.indexed) {
        _woodKnock(
          out,
          at,
          pitch: i == 0 ? 0.72 : 0.9 + (i.isEven ? 0.12 : -0.04),
          amp: math.pow(0.78, i).toDouble(),
          weight: i == 0 ? 2.2 : 0.6,
        );
        at += gap;
      }
      return out;
    case Sfx.draw:
      // Two equal notes: neither up nor down.
      final out = buffer(0.55);
      _mallet(out, 0, _a4, 0.4, 0.08);
      _mallet(out, 0.17, _a4, 0.32, 0.1);
      return out;
    case Sfx.correct:
      final out = buffer(0.42);
      _mallet(out, 0, _d5, 0.35, 0.06);
      _mallet(out, 0.075, _a5, 0.4, 0.08);
      return out;
    case Sfx.wrong:
      // Two muted knocks, falling: clear without scolding.
      final out = buffer(0.36);
      _tap(out, 0, pitch: 0.7, amp: 0.3);
      _mallet(out, 0, _e4, 0.45, 0.04, bright: 0.25);
      _tap(out, 0.11, pitch: 0.6, amp: 0.3);
      _mallet(out, 0.11, _c4, 0.5, 0.055, bright: 0.25);
      return out;
    case Sfx.hint:
      final out = buffer(0.4);
      _mallet(out, 0, _a5, 0.2, 0.09, bright: 0.5);
      return out;
    case Sfx.solved:
      final out = buffer(0.85);
      _mallet(out, 0, _d5, 0.28, 0.07);
      _mallet(out, 0.08, _fs5, 0.28, 0.07);
      _mallet(out, 0.16, _a5, 0.3, 0.08);
      _mallet(out, 0.24, _d6, 0.36, 0.17);
      return out;
  }
}

// ---- Loudness -------------------------------------------------------------

/// How loud each event should sound (dB, see [loudness]). A move is the
/// reference; bigger events sit a little above it, never far.
const loudnessTargets = <Sfx, double>{
  Sfx.move: -18,
  Sfx.castle: -18,
  Sfx.capture: -16,
  Sfx.promote: -17,
  Sfx.check: -16,
  Sfx.mate: -15,
  Sfx.draw: -18,
  Sfx.correct: -19,
  Sfx.wrong: -19,
  Sfx.hint: -23,
  Sfx.solved: -17,
};

/// The highest any sample goes (−1 dB).
const _ceiling = 0.89;

/// Perceived loudness in dB: the loudest 50 ms after the K-weighting filters
/// of ITU-R BS.1770, which follow how sensitive the ear is by pitch.
double loudness(Float64List samples) {
  final k = _biquad(
    _biquad(
      samples,
      1.53512485958697,
      -2.69169618940638,
      1.19839281085285,
      -1.69065929318241,
      0.73248077421585,
    ),
    1,
    -2,
    1,
    -1.99004745483398,
    0.99007225036621,
  );
  const window = sampleRate ~/ 20;
  var sum = 0.0, best = 0.0;
  for (var i = 0; i < k.length; i++) {
    sum += k[i] * k[i];
    if (i >= window) sum -= k[i - window] * k[i - window];
    best = math.max(best, sum);
  }
  return best <= 0 ? -120 : 10 * math.log(best / window) / math.ln10;
}

double _peak(Float64List s) => s.fold(0.0, (m, v) => math.max(m, v.abs()));

/// Rounds off the tallest spikes, so a hard or heavy hit can be loud without
/// one sample deciding its level.
Float64List _softClip(Float64List out) {
  double tanh(double x) =>
      (math.exp(x) - math.exp(-x)) / (math.exp(x) + math.exp(-x));
  final peak = _peak(out);
  for (var i = 0; i < out.length; i++) {
    out[i] = tanh(1.6 * out[i] / peak) / tanh(1.6);
  }
  return out;
}

/// Sets [out] to the loudness of [sfx] and fades its last 8 ms to silence.
Float64List _level(Float64List out, Sfx sfx, {bool softClip = false}) {
  const fade = 353;
  for (var i = 0; i < fade && i < out.length; i++) {
    out[out.length - 1 - i] *= i / fade;
  }
  if (softClip) _softClip(out);
  var gain = math
      .pow(10, (loudnessTargets[sfx]! - loudness(out)) / 20)
      .toDouble();
  gain = math.min(gain, _ceiling / _peak(out));
  for (var i = 0; i < out.length; i++) {
    out[i] *= gain;
  }
  return out;
}

/// The samples of [sfx] in [theme], each between −1 and 1. With [after],
/// that sound comes first and [sfx] follows it: the piece landing, then the
/// verdict on the move; or your move, then the reply.
Float64List synthesize(SoundTheme theme, Sfx sfx, {Sfx? after}) {
  final clip =
      theme == SoundTheme.board &&
      (sfx == Sfx.check || sfx == Sfx.promote || sfx == Sfx.mate);
  final own = _level(
    theme == SoundTheme.board ? _board(sfx) : _tones(theme, sfx),
    sfx,
    softClip: clip,
  );
  if (after == null) return own;
  final lead = synthesize(theme, after);
  final gap =
      (sampleRate * (sfx.category == SoundCategory.puzzles ? 0.08 : 0.22))
          .round();
  final out = Float64List(math.max(lead.length, gap + own.length));
  out.setAll(0, lead);
  for (var i = 0; i < own.length; i++) {
    out[gap + i] += own[i];
  }
  final peak = _peak(out);
  if (peak > _ceiling) {
    for (var i = 0; i < out.length; i++) {
      out[i] *= _ceiling / peak;
    }
  }
  return out;
}

/// [synthesize] as a 16-bit mono WAV file.
Uint8List wavFor(SoundTheme theme, Sfx sfx, {Sfx? after}) {
  final samples = synthesize(theme, sfx, after: after);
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
