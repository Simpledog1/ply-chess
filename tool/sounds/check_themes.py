"""Measures the finished sounds and stops at the first one out of bounds. It cannot tell whether they sound nice."""
import sys
import wave
from collections import defaultdict
from pathlib import Path

import numpy as np
from scipy.signal import fftconvolve

from build_themes import OUT, TARGET, THEMES, events
from dsp import SR, loudness, true_peak

TAKES = {"move": 4, "capture": 3, "castle": 2}


def load(path):
    with wave.open(str(path)) as w:
        assert (w.getnchannels(), w.getsampwidth(), w.getframerate()) == (1, 2, SR), path
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32767


def share(x, a, b):
    p, f = np.abs(np.fft.rfft(x)) ** 2, np.fft.rfftfreq(len(x), 1 / SR)
    return p[(f >= a) & (f < b)].sum() / p.sum()


def purity(x):
    """How much of the first 0.15 s is one single partial. A real instrument has overtones and a strike; near 1 is a beep."""
    y = x[:int(0.15 * SR)] * np.hanning(2 * int(0.15 * SR))[-int(0.15 * SR):][:len(x)]
    p, f = np.abs(np.fft.rfft(y, 2 ** 16)) ** 2, np.fft.rfftfreq(2 ** 16, 1 / SR)
    top = f[np.argmax(p)]
    return p[np.abs(f - top) < 14].sum() / p.sum()


if __name__ == "__main__":
    bad = []
    for theme in THEMES:
        takes = defaultdict(list)
        for p in sorted((OUT / theme).glob("*.wav")):
            takes[p.stem.rsplit("_", 1)[0]].append(load(p))
        assert set(takes) == set(events(theme)), theme
        # Piano's keys ring on and its strings swell after the hammer, so its bounds are a little wider.
        latest, longest, tail = (10, 3, 0.8) if theme == "piano" else (8, 2.7, 0.62)
        print(f"\n{theme:12}take  length  loud  target  peak dB  lead ms  DC      2-5k   >5k  <80Hz  pure     end")
        for event, target in ((e, TARGET[e]) for e in events(theme)):
            assert len(takes[event]) == TAKES.get(event, 1), (theme, event)
            for i, x in enumerate(takes[event]):
                peak = np.abs(x).max()
                lead = np.argmax(np.abs(x) > peak * 0.02) / SR * 1000
                row = (loudness(x), 20 * np.log10(true_peak(x)), lead, x.mean(), np.abs(x[-44:]).max())
                print(f"{event:12}{i + 1:4}{len(x) / SR:7.2f}s{row[0]:7.1f}{target:7}{row[1]:9.1f}{lead:8.2f}{row[3]:9.5f}{share(x, 2000, 5000):7.0%}{share(x, 5000, 2e4):6.0%}{share(x, 0, 80):6.0%}{purity(x):6.0%}{row[4]:8.4f}")
                strike = np.argmax(np.abs(x) > peak * 0.5) / SR * 1000  # a move must answer the hand at once
                for ok, why in [(event not in TAKES or strike < latest, f"strikes after {strike:.0f} ms"),
                                (abs(row[0] - target) < 0.5, "level"), (row[1] <= -1, "peak"), (lead < 1, "late"), (abs(row[3]) < 0.0005, "DC"),
                                (row[4] < 0.002 and abs(x[0]) < 0.002, "ends"), (len(x) / SR < longest, "long"), (purity(x) < 0.9, "beep"), (share(x, 0, 80) < 0.05, "rumble"),
                                (event not in TAKES or len(x) / SR < tail, "tail")]:
                    if not ok:
                        bad.append(f"{theme} {event} {i + 1}: {why}")
            for i, a in enumerate(takes[event]):  # takes must be different recordings, not copies
                for b in takes[event][i + 1:]:
                    alike = np.abs(fftconvolve(a, b[::-1])).max() / np.sqrt((a ** 2).sum() * (b ** 2).sum())
                    if alike > 0.97:
                        bad.append(f"{theme} {event}: two takes alike ({alike:.3f})")
    print("\n" + ("\n".join(bad) or "all within bounds"))
    sys.exit(bool(bad))
