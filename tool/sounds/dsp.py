"""Reading, measuring and shaping recordings. Nothing in here makes a sound: no oscillator, no noise."""
import subprocess
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy.signal import butter, lfilter, resample_poly, sosfiltfilt

SR = 44100
CEILING = 0.88  # just under -1 dBFS, also between samples (see true_peak)


@lru_cache(None)
def read(path):
    """A recording as mono floats at 44.1 kHz, without DC."""
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float)
    return x - x.mean()


def band(x, low=None, high=None, order=2):
    """Zero-phase filters, padded so that a cut edge does not ring."""
    pad = np.zeros(2048)
    y = np.concatenate([pad, x, pad])
    if low:
        y = sosfiltfilt(butter(order, low, "high", fs=SR, output="sos"), y)
    if high:
        y = sosfiltfilt(butter(order, high, "low", fs=SR, output="sos"), y)
    return y[2048:-2048]


def bell(x, hz, db, q=0.8):
    """A gentle parametric EQ dip or lift."""
    a, w = 10 ** (db / 40), 2 * np.pi * hz / SR
    alpha = np.sin(w) / (2 * q)
    b = np.array([1 + alpha * a, -2 * np.cos(w), 1 - alpha * a])
    c = np.array([1 + alpha / a, -2 * np.cos(w), 1 - alpha / a])
    return lfilter(b / c[0], c / c[0], x)


def speed(x, semitones):
    """Tape speed: the only pitch change used."""
    if abs(semitones) < 0.005:
        return x
    return resample_poly(x, 4000, round(4000 * 2 ** (semitones / 12)))


def onset(x, share=0.1):
    """The first sample that is clearly part of the hit."""
    return int(np.argmax(np.abs(x) > np.abs(x).max() * share))


def loudness(x):
    """The loudest 50 ms in dB after the BS.1770 K-weighting: the same measure as lib/audio/synth.dart."""
    y = lfilter([1.53512485958697, -2.69169618940638, 1.19839281085285], [1, -1.69065929318241, 0.73248077421585], x)
    y = lfilter([1, -2, 1], [1, -1.99004745483398, 0.99007225036621], y)
    s = np.concatenate([[0], np.cumsum(np.concatenate([y, np.zeros(SR // 20)]) ** 2)])
    return 10 * np.log10(max((s[SR // 20:] - s[:-(SR // 20)]).max() / (SR // 20), 1e-12))


def true_peak(x):
    return np.abs(resample_poly(np.concatenate([x, np.zeros(64)]), 4, 1)).max()


def pitch(x, guess, reach=0.8, start=0.06):
    """The real pitch near MIDI note `guess`, and how sure (0 to 1)."""
    f = 440 * 2 ** ((guess - 69) / 12)
    y = x[onset(x) + int(start * SR):][:22050]
    p = np.abs(np.fft.rfft(y * np.hanning(len(y)), 2 ** 17)) ** 2
    r = np.fft.irfft(p)
    lo, hi = int(SR / f * 2 ** (-reach / 12)), int(SR / f * 2 ** (reach / 12)) + 2
    i = lo + int(np.argmax(r[lo:hi]))
    a, b, c = r[i - 1:i + 2]
    at = i + (a - c) / (2 * (a - 2 * b + c)) if lo < i < hi - 1 else i
    return 69 + 12 * np.log2(SR / at / 440), r[i] / r[0]


def peak_pitch(x, guess, reach=0.6):
    """For metal bars, whose overtones are out of tune: the strongest partial near MIDI note `guess`, and its share."""
    y = x[onset(x) + int(0.05 * SR):][:22050]
    p = np.abs(np.fft.rfft(y * np.hanning(len(y)), 2 ** 17)) ** 2
    f = np.fft.rfftfreq(2 ** 17, 1 / SR)
    mid = 440 * 2 ** ((guess - 69) / 12)
    near = (f > mid * 2 ** (-reach / 12)) & (f < mid * 2 ** (reach / 12))
    return 69 + 12 * np.log2(f[near][np.argmax(p[near])] / 440), p[near].max() / p.max()


NOTES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def midi(name):
    """'C#4' or 'eb5' to a MIDI number (C4 = 60)."""
    name = name.lower()
    return NOTES[name[0]] + name.count("#") - name[1:].count("b") + 12 * (int(name[-1]) + 1)
