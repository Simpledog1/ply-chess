"""Builds kiv's recorded sounds from CC0 recordings: four whole themes, and the cues of Board.

    python tool/sounds/build_themes.py          writes assets/sounds/<theme>/<event>_<take>.wav

Every sound is a cut, mixed and filtered recording. There is no oscillator and no noise generator, and a missing or
changed recording stops the script. The recordings are in tool/sounds/originals, and recordings.csv lists them with
their pages, licences and checksums. Set KIV_SOUND_SRC to read them from another folder.
Needs Python 3 with numpy and scipy, and ffmpeg on the PATH.
"""
import csv
import hashlib
import os
import re
import sys
import wave
from pathlib import Path

import numpy as np

from dsp import CEILING, SR, band, bell, loudness, midi, onset, peak_pitch, pitch, read, speed, true_peak

ROOT = Path(__file__).resolve().parents[2]
SRC = Path(os.environ.get("KIV_SOUND_SRC", Path(__file__).with_name("originals")))
OUT = ROOT / "assets" / "sounds"
LOG = Path(__file__).with_name("recordings.csv")
MOST = 2.05  # semitones: no recording is ever stretched further

# The same levels as loudnessTargets in lib/audio/synth.dart, so every theme is as loud as Board.
TARGET = dict(move=-18, castle=-18, capture=-16, promote=-17, check=-16, mate=-15, draw=-18, correct=-19, wrong=-19, hint=-23, solved=-17, cycle=-17)

used = {}
with open(LOG, encoding="utf8", newline="") as f:
    LOGGED = {r["file"]: r for r in csv.DictReader(f)}


def recording(file):
    """Only a logged, unchanged CC0 recording gets in."""
    row = LOGGED[file]
    assert row["license"] == "CC0-1.0", file
    if file not in used:
        assert hashlib.sha256((SRC / file).read_bytes()).hexdigest() == row["sha256"], file + " is not the logged recording"
        used[file] = set()
    used[file].add(now)
    return read(str(SRC / file))


def shape(x, attack=0.0004, hold=None, tau=0.05, length=None, fade=0.03):
    """Starts at the hit, damps like a hand on the string after `hold`, and always fades to silence."""
    x = x[max(0, onset(x, 0.06) - int(0.0005 * SR)):]
    x = x[:int(length * SR)].copy() if length else x.copy()
    a = max(2, int(attack * SR))
    x[:a] *= np.linspace(0, 1, a)
    if hold is not None:
        t = np.arange(len(x)) / SR - hold
        x *= np.exp(-np.maximum(t, 0) / tau)
        x = x[:int((hold + tau * 7) * SR)]
    k = min(len(x), int(fade * SR))
    x[-k:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, k))
    return x


def level(x):
    """Every layer starts equally loud (-20 dB); the mix decides from there."""
    return x * 10 ** ((-20 - loudness(x)) / 20)


def hit(file, at, length, semitones=0.0, low=80, high=7000, tau=None, hold=0.02, fade=0.02):
    """One real knock, click or tap cut out of a longer recording."""
    assert abs(semitones) <= MOST
    x = recording(file)[max(0, int((at - 0.012) * SR)):int((at + length) * SR)]
    x = band(speed(x, semitones), low, high)
    x = x[max(0, onset(x, 0.4) - int(0.003 * SR)):]  # not the noise before it
    return level(shape(x, hold=hold if tau else None, tau=tau or 0, fade=fade))


VCSL, VSCO = "vcsl/", "vsco/"
PIANO = VCSL + "Chordophones/Zithers/Upright Piano, Knight/"
# file, note names and how far they lie below the real pitch (octaves)
KIT = {
    "soft": (PIANO + "Sustains/", r"Player_vl1_rr1_(.*)\.wav", 1),
    "firm": (PIANO + "Sustains/", r"Player_vl2_rr1_(.*)\.wav", 1),
    "vibes": (VCSL + "Idiophones/Struck Idiophones/Vibraphone/Soft Mallets/", r"Vibes_soft_(..)_", 1),
    "glock": (VCSL + "Idiophones/Struck Idiophones/Glockenspiel/", r"glock_medium_(..)_", 1),
    "harp": (VSCO + "Strings/Harp/", r"KSHarp_(..)_", 0),
    "cello": (VSCO + "Strings/Cello Section/pizzT/", r"pizzT_(?!D4|F4|E3)(..)_v1_RR1", 1),  # those three have no clear pitch
    "lyre": ("cithara/Samples/muted_finger/", r"cithara_(.*?)_muted_finger_rr(?P<take>\d)", 0),
    "nail": ("cithara/Samples/muted_nail/", r"cithara_(.*?)_muted_nail_rr(?P<take>\d)", 0),
}


def note(kind, name, hold=None, tau=0.3, length=2.0, low=60, high=9000, take=1, near=None):
    """A real recorded note. `near` asks for the recording of a neighbouring note, for another real take."""
    folder, pattern, octaves = KIT[kind]
    want = midi(name)
    found = []
    for file in LOGGED:
        m = file.startswith(folder) and re.match(pattern, file[len(folder):])
        if m and int(m.groupdict().get("take") or take) == take:
            found.append((midi(m[1]) + 12 * octaves, file))
    key, file = min(found, key=lambda k: abs(k[0] - (midi(near) if near else want)))
    x = recording(file)
    real = key
    if kind not in ("lyre", "nail"):  # damped plucks are knocks with a hint of pitch, too short to measure closely
        real, sure = (peak_pitch if kind == "glock" else pitch)(x, key)
        assert sure > 0.6 and abs(real - key) < 0.45, f"{file}: {real - key:+.2f} {sure:.2f}"
    assert abs(want - real) <= MOST + 0.2, f"{kind} {name}: {want - real:+.1f} semitones from {file}"
    x = band(speed(x[:int((length + 0.6) * SR * 1.13)], want - real), low, high)
    if kind in ("lyre", "nail"):  # from the string's snap, not the finger settling on it, which would feel like lag
        x = x[max(0, onset(x, 0.6) - int(0.003 * SR)):]
    return level(shape(x, hold=hold, tau=tau, length=length, fade=min(0.25, length * 0.3)))


def mix(*layers):
    """(seconds, dB, sound) layers on one track."""
    out = np.zeros(max(int(at * SR) + len(x) for at, _, x in layers))
    for at, db, x in layers:
        i = int(at * SR)
        out[i:i + len(x)] += x * 10 ** (db / 20)
    return out


def chord(kind, names, at=0.0, db=0.0, roll=0.012, **shape_of):
    """Notes one after another, `roll` seconds apart, the way fingers land."""
    return [(at + i * roll, db - 0.6 * (i % 2), note(kind, n, **shape_of)) for i, n in enumerate(names)]


def master(x, event, high, dip):
    """Sub-rumble out, 2-5 kHz eased, level set, clean ends."""
    x = bell(band(x, 55, high), 3200, dip)
    x = x[max(0, onset(x, 0.02) - int(0.0004 * SR)):]
    x[:20] *= np.linspace(0, 1, 20)
    quiet = np.abs(x) > np.abs(x).max() * 0.0016
    x = x[:len(x) - int(np.argmax(quiet[::-1]))]
    k = min(len(x) // 3, int(0.03 * SR))
    fade = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, k))
    x[-k:] *= fade
    x = x - x.mean() * np.concatenate([np.linspace(0, 1, 40), np.ones(len(x) - 40 - k), fade]) if len(x) > 40 + k else x
    want = 10 ** ((TARGET[event] - loudness(x)) / 20)
    y = x * want
    drive = 1.0
    while true_peak(y) > CEILING and drive < 4:
        # A sharp click can be all peak: round it off a little rather than let it stay quiet.
        drive *= 1.15
        y = np.tanh(x / np.abs(x).max() * drive)
        y *= 10 ** ((TARGET[event] - loudness(y)) / 20)
    return y * min(1, CEILING / true_peak(y))


# ---- Piano: an upright with its wooden action ------------------------------------------------------------------

TAP = "freesound/556387_tap.wav"  # the wooden board tap kiv already ships for Board


def knock(db_high=1800, semitones=0.0):
    return hit(TAP, 0.02, 0.09, semitones, 90, db_high, tau=0.02, hold=0.012)


def piano(event):
    low = dict(hold=0.05, tau=0.045, length=0.45, high=8000)
    ring = dict(hold=0.45, tau=0.28, length=1.9)
    mid = dict(hold=0.22, tau=0.13, length=1.1)
    if event == "move":  # one key, four hammers: F4 from four different recordings
        return [mix((0, -5, knock(1700, s)), (0.001, 0, note(k, "F4", near=n, **low)))
                for k, n, s in [("firm", "F4", 0), ("firm", "G4", -.4), ("soft", "F4", .3), ("firm", "D#4", -.2)]]
    if event == "capture":
        return [mix((0, -2, knock(2200, s)), (0.001, 0, note(k, "F3", near=n, **low)), (0.004, -3, note(k, "C4", near=m, **low)))
                for k, n, m, s in [("firm", "F3", "C#4", -1), ("soft", "G3", "B3", -.6), ("firm", "D#3", "B3", -1.4)]]
    if event == "castle":
        return [mix((0, -5, knock()), (0, 0, note(a, "F4", near=n, **low)), (gap, -6, knock(1700, -.8)), (gap, -1, note(b, "C4", **low)))
                for a, b, n, gap in [("soft", "firm", "F4", .125), ("firm", "soft", "G4", .115)]]
    if event == "promote":
        return [mix((0, -5, knock()), *chord("soft", ["F4", "A4", "C5"], .02, 0, .075, **mid), (.25, 1, note("firm", "F5", **mid)))]
    if event == "check":  # open and unresolved: it asks for an answer
        return [mix((0, -5, knock()), *chord("firm", ["C4", "A#4", "E5"], 0, 0, .008, hold=.2, tau=.14, length=1.0))]
    if event == "mate":
        return [mix((0, 0, knock(2200, -1.5)), *chord("firm", ["D3", "A#3", "F4"], 0, 0, .012, **mid), *chord("firm", ["F3", "C4", "A4", "C5", "F5"], .30, 1, .018, **ring))]
    if event == "draw":  # the same open chord twice: neither side moves on
        return [mix(*chord("soft", ["F3", "C4", "G4"], 0, 0, .014, **mid), *chord("soft", ["F3", "C4", "G4"], .36, -3, .018, **(ring | dict(hold=.3))))]
    if event == "correct":
        return [mix((0, 0, note("soft", "C5", **mid)), (.085, 1, note("soft", "F5", **mid)))]
    if event == "wrong":  # two low damped keys, a step down
        d = dict(hold=.07, tau=.055, length=.5, high=2600)
        return [mix((0, 0, note("soft", "D4", **d)), (.13, 0, note("soft", "C4", **d)), (.13, -9, knock(1200, -1)))]
    if event == "hint":
        return [mix((0, 0, note("soft", "C6", hold=.14, tau=.12, length=.8, high=6000)))]
    if event == "solved":
        return [mix((0, -3, note("soft", "F3", **ring)), *chord("soft", ["A4", "C5", "F5"], .03, 0, .085, **(ring | dict(hold=.32))))]
    return [mix(*chord("firm", ["A#3", "F4", "D5"], 0, 0, .02, **mid), *chord("firm", ["C4", "G4", "E5"], .30, 0, .02, **mid),
                *chord("firm", ["F3", "C4", "A4", "F5"], .62, 1, .03, **(ring | dict(hold=.6, tau=.3, length=1.9))), (.80, -2, note("soft", "A5", **ring)))]


# ---- Strings: muted lyre, harp and plucked cellos ---------------------------------------------------------------


def strings(event):
    damp = dict(hold=.06, tau=.05, length=.5, high=6500)
    ring = dict(hold=.4, tau=.3, length=1.9)
    mid = dict(hold=.2, tau=.14, length=1.0)

    def pluck(name, take):  # the nail's snap on top of the finger's tone, both real plucks of that string
        return mix((0, -6, note("lyre", name, take=take, **damp)), (0, 0, note("nail", name, take=take, low=200, **damp)))

    if event == "move":  # one lyre string, four real plucks
        return [mix((0, 0, pluck("E4", t))) for t in (1, 2, 3, 4)]
    if event == "capture":
        return [mix((0, 0, note("nail", "B4", take=t, **damp)), (.006, 1, note("cello", "E3", near=n, hold=.06, tau=.05, length=.5))) for t, n in [(1, "E3"), (2, "D3"), (3, "F3")]]
    if event == "castle":
        return [mix((0, 0, pluck("E4", t)), (g, 0, pluck("B4", t))) for t, g in [(1, .12), (3, .11)]]
    if event == "promote":
        return [mix((0, -3, pluck("E4", 2)), *chord("harp", ["E4", "B4", "E5", "G#5"], .03, 0, .06, **mid))]
    if event == "check":  # a firm double pluck
        return [mix((0, 0, note("cello", "B2", hold=.12, tau=.08, length=.7)), (0, 0, note("harp", "B4", hold=.06, tau=.05, length=.4)),
                    (.10, 1, note("harp", "F#5", **mid)), (.10, 0, note("harp", "B4", near="A4", **mid)))]
    if event == "mate":  # a full strum over the lowest cello string
        return [mix((0, 2, note("cello", "E2", hold=.6, tau=.3, length=1.7)), *chord("harp", ["E3", "B3", "E4", "G#4", "B4", "E5"], .02, 0, .042, **ring))]
    if event == "draw":
        return [mix(*chord("harp", ["B3", "F#4"], 0, 0, .02, **mid), *chord("harp", ["B3", "F#4"], .32, -3, .02, **mid))]
    if event == "correct":
        return [mix((0, 0, note("harp", "B4", **mid)), (.08, 1, note("harp", "E5", **mid)))]
    if event == "wrong":
        d = dict(hold=.09, tau=.06, length=.5)
        return [mix((0, 0, note("cello", "C#3", **d)), (.13, 0, note("cello", "A2", **d)))]
    if event == "hint":
        return [mix((0, 0, note("harp", "B5", hold=.12, tau=.12, length=.7)))]
    if event == "solved":
        return [mix(*chord("harp", ["E4", "F#4", "G#4", "B4", "E5"], 0, 0, .055, **ring))]
    return [mix((0, 0, note("cello", "A2", hold=.3, tau=.12, length=.9)), *chord("harp", ["A3", "E4", "C#5"], .01, 0, .04, **mid),
                (.42, 1, note("cello", "E2", hold=.8, tau=.35, length=2.0)), *chord("harp", ["E3", "B3", "E4", "G#4", "B4", "E5", "G#5"], .44, 0, .055, **(ring | dict(hold=.7, length=2.2))))]


# ---- Stone: Yunzi go stones on a wooden board, a dropped stone, vibraphone -------------------------------------

GO, BOARD, STONE = "freesound/840425_preview.mp3", "freesound/588317_preview.mp3", "freesound/369981.wav"


def stone(event):
    def small(i, s=0.0):
        return hit(GO, [5.340, 9.240, 14.201, 18.430, 12.717, 23.310][i], .12, s, 110, 6500, tau=.025, hold=.03)

    def big(i, s=0.0):
        return hit(BOARD, [.136, 1.416, 2.758, 5.057, 6.206][i], .2, s, 90, 6000, tau=.04, hold=.05)

    def thud(i, s=0.0):  # only the body of the stone, not the wind around it
        return hit(STONE, [4.594, 13.163, 18.808, 24.512][i], .13, s, 130, 1600, tau=.03, hold=.03)

    def struck(name, at, db=0.0, i=1, **shape_of):  # the bar alone is nearly a pure tone: a pebble lands with it
        return [(at, db, note("vibes", name, **shape_of)), (at, db - 3, small(i))]

    ring = dict(hold=.5, tau=.3, length=1.9)
    mid = dict(hold=.2, tau=.15, length=1.0)
    if event == "move":
        return [mix((0, 0, small(i)), (.001, -4, thud(t, s))) for i, t, s in [(0, 2, 0), (1, 1, .6), (2, 2, -.7), (3, 1, 0)]]
    if event == "capture":  # stone against stone, then the board
        return [mix((0, -3, small(i, 1)), (.022, 0, big(b, -1)), (.022, -2, thud(t, -1))) for i, b, t in [(4, 0, 1), (5, 2, 3), (1, 4, 0)]]
    if event == "castle":
        return [mix((0, 0, small(i)), (0, -4, thud(2)), (g, -1, small(j, -1)), (g, -4, thud(1, -.5))) for i, j, g in [(0, 2, .13), (3, 4, .12)]]
    if event == "promote":
        return [mix((0, 0, small(2)), *struck("C5", .10, -1, 0, **mid), *struck("G5", .185, -1, 3, **mid), *struck("C6", .27, 0, 1, **mid))]
    if event == "check":
        return [mix((0, -1, big(1)), (0, -5, thud(3)), *chord("vibes", ["D5", "G5"], .01, 0, .006, hold=.22, tau=.14, length=1.0))]
    if event == "mate":  # a heavy stone set down, and the slab answers
        return [mix((0, 1, big(2, -2)), (.002, 2, thud(0, -2)), *chord("vibes", ["A3", "E4", "A4", "C5"], .03, 0, .02, **ring), (.26, -5, big(3, -1.5)))]
    if event == "draw":
        return [mix((0, -3, small(0)), *chord("vibes", ["G4", "D5"], .0, 0, .01, **mid), (.34, -6, small(3)), *chord("vibes", ["G4", "D5"], .34, -3, .01, **mid))]
    if event == "correct":
        return [mix(*struck("E5", 0, 0, 0, **mid), *struck("A5", .09, 1, 3, **mid))]
    if event == "wrong":
        d = dict(hold=.08, tau=.06, length=.5)
        return [mix((0, -5, thud(1)), (0, 0, note("vibes", "D4", **d)), (.13, -5, thud(2, -1)), (.13, 0, note("vibes", "C4", **d)))]
    if event == "hint":
        return [mix(*struck("E6", 0, 0, 4, hold=.14, tau=.12, length=.8))]
    if event == "solved":
        return [mix(*struck("C5", 0, 0, 0, **ring), *struck("E5", .09, -1, 3, **ring), *struck("B5", .18, -1, 2, **ring), *struck("C6", .27, 0, 1, **ring))]
    return [mix((0, -3, big(0)), *chord("vibes", ["F4", "A4", "E5"], .0, 0, .03, **mid), (.40, -3, big(2, -1)),
                *chord("vibes", ["C4", "G4", "B4", "E5", "G5", "C6"], .40, 0, .07, **(ring | dict(hold=.8, length=2.2))))]


# ---- Clockwork: typewriter, clock, winding spring, desk bell -----------------------------------------------------

KEYS, WIND, CLOCK = "freesound/204465.wav", "freesound/336608.wav", "freesound/81973.wav"
SHUTTER, DESK, CHIME = "freesound/151792.wav", "freesound/221515.wav", "freesound/42137.wav"


def clockwork(event):
    def key(i, s=-1.0, high=3600):  # felt under the key: the hard edge of the hammer is filtered off
        return hit(KEYS, [.490, 1.063, 1.285, 2.376, 2.661, 3.105, 3.905, 4.547][i], .1, s, 110, high, tau=.022, hold=.022)

    def ratchet(i, s=0.0):
        return hit(WIND, [2.629, 3.757, 3.884, 4.057, 4.311, .408][i], .03, s, 200, 4200, fade=.012)

    def tick(i):
        return hit(CLOCK, [.979, 1.334, 1.809, 2.165][i], .06, 0, 300, 4200, tau=.012, hold=.022)

    def bellhop(length, tau, s=-.49):  # tuned from 49 cents above A7 to A7
        return hit(DESK, .265, length, s, 300, 5200, tau=tau, hold=.12, fade=.15)

    def chime(length, tau):  # from after the strike: the recording clips in its first tenth of a second
        return hit(CHIME, .16, length, 0, 300, 5000, tau=tau, hold=.25, fade=.3)

    ring = dict(hold=.4, tau=.28, length=1.7, high=7000)
    mid = dict(hold=.18, tau=.14, length=.9, high=7000)
    if event == "move":
        return [mix((0, 0, key(i))) for i in (0, 2, 3, 6)]
    if event == "capture":  # two parts of the machine meet
        return [mix((0, 0, key(i, -1.8)), (.030, -3, hit(SHUTTER, at, .06, -2, 120, 2600, tau=.02, hold=.02)), (.030, -3, key(j, -2, 2200))) for i, at, j in [(1, .374, 4), (4, .482, 5), (7, .374, 0)]]
    if event == "castle":
        return [mix((0, 0, key(i)), (g, -1, key(j, -1.6))) for i, j, g in [(0, 5, .125), (3, 7, .115)]]
    if event == "promote":
        return [mix(*[(i * .045, -6 + i, ratchet(i)) for i in range(4)], *chord("glock", ["A5", "D6", "F#6"], .16, 0, .07, **mid))]
    if event == "check":  # the desk bell
        return [mix((0, -2, key(2)), (.012, -7, bellhop(.8, .12)), *chord("glock", ["A5", "A6"], .012, 0, .004, hold=.14, tau=.12, length=.9, high=4500))]
    if event == "mate":  # the clock strikes and the spring runs down
        return [mix((0, 1, key(1, -2)), (.02, 0, chime(1.7, .32)), (.02, -4, note("glock", "D6", **ring)), *[(t, -8 - i, ratchet(i % 5, -i * .3)) for i, t in enumerate((.30, .40, .52, .67, .86))])]
    if event == "draw":  # tick, tock, and nobody wins
        return [mix(*[(i * .24, 0 if i % 2 == 0 else -1, tick(i)) for i in range(4)], (0, -5, note("glock", "A5", **mid)), (.48, -7, note("glock", "A5", **mid)))]
    if event == "correct":
        return [mix((0, -4, ratchet(3)), (0, 0, note("glock", "A5", **mid)), (.085, 1, note("glock", "D6", **mid)))]
    if event == "wrong":
        return [mix((0, 0, key(3, -2, 1500)), (.13, 0, key(6, -2, 1100)))]
    if event == "hint":
        return [mix((0, -6, ratchet(1)), (.004, 0, note("glock", "A6", near="G6", hold=.12, tau=.12, length=.7, high=6000)))]
    if event == "solved":
        return [mix((0, -4, key(5)), *chord("glock", ["D6", "F#6", "A6"], .03, 0, .085, **ring), (.285, 0, note("glock", "D7", **ring)))]
    return [mix(*[(i * .05, -8 + i, ratchet(i % 5)) for i in range(6)], *chord("glock", ["G5", "B5", "D6"], .32, 0, .06, **mid),
                *chord("glock", ["A5", "D6", "F#6", "A6", "D7"], .68, 0, .075, **ring), (1.06, -5, bellhop(1.0, .2)))]


# ---- Board: its cues only ----------------------------------------------------------------------------------------

CUES = ("draw", "correct", "wrong", "hint", "solved", "cycle")  # its piece sounds come from lib/audio/synth.dart


def board(event):
    """Plucked cello and harp in D major, each landing with the wooden tap the pieces make."""
    ring = dict(hold=.38, tau=.26, length=1.7, high=6000)
    mid = dict(hold=.16, tau=.12, length=.9, high=6000)
    low = dict(hold=.14, tau=.10, length=.8, high=3000)
    if event == "draw":  # the same open fifth twice: neither up nor down
        return [mix(*[l for at, db, s in ((0, 0, 0), (.30, -2, -.4)) for l in (
            (at, db - 7, knock(1700, s)), (at, db, note("cello", "D3", **low)), (at + .004, db - 1, note("harp", "A4", **mid)))])]
    if event == "correct":
        return [mix((0, -5, knock(2000)), (0, 0, note("harp", "D5", **mid)), (.08, -9, knock(2200, 1)), (.08, 1, note("harp", "A5", **mid)))]
    if event == "wrong":  # two muted plucks, falling: clear without scolding
        d = dict(hold=.07, tau=.05, length=.45, high=1800)
        return [mix((0, -4, knock(1300, -1)), (0, 0, note("harp", "E4", **d)), (.13, -4, knock(1000, -2)), (.13, 0, note("harp", "C#4", **d)))]
    if event == "hint":
        return [mix((0, -8, knock(1800, 1)), (0, 0, note("harp", "A5", hold=.12, tau=.11, length=.7, high=5000)))]
    if event == "solved":
        return [mix((0, -5, knock(2000)), (0, -3, note("cello", "D3", **(low | dict(hold=.3, tau=.2, length=1.3)))),
                    *chord("harp", ["D5", "F#5", "A5"], 0, 0, .08, **mid), (.24, 1, note("harp", "D6", **ring)))]
    return [mix((0, -4, knock(2000)), (0, 0, note("cello", "G2", **(low | dict(hold=.3)))), *chord("harp", ["G4", "B4", "D5"], .01, 0, .05, **mid),
                (.44, -3, knock(1800, -1)), (.44, 1, note("cello", "D3", hold=.7, tau=.3, length=1.9, high=3500)),
                *chord("harp", ["D4", "A4", "D5", "F#5", "A5", "D6"], .46, 0, .065, **(ring | dict(hold=.6, length=2.0))))]


THEMES = {"board": (board, 7000, -2), "piano": (piano, 9000, -1), "strings": (strings, 9000, -2), "stone": (stone, 7500, -3), "clockwork": (clockwork, 6500, -5)}


def events(theme):
    return CUES if theme == "board" else TARGET


def save(path, x):
    pcm = np.round(x * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


if __name__ == "__main__":
    for theme, (make, high, dip) in THEMES.items():
        if len(sys.argv) > 1 and theme not in sys.argv[1:]:
            continue
        folder = OUT / theme
        folder.mkdir(parents=True, exist_ok=True)
        for old in folder.glob("*.wav"):
            old.unlink()
        for event in events(theme):
            now = f"{theme}/{event}"
            for i, x in enumerate(make(event)):
                save(folder / f"{event}_{i + 1}.wav", master(x, event, high, dip))
    if len(sys.argv) == 1:
        (ROOT / "build").mkdir(exist_ok=True)
        (ROOT / "build" / "sound-used.txt").write_text("\n".join(f"{f}\t{' '.join(sorted(e))}" for f, e in sorted(used.items())), encoding="utf8")
        print(len(used), "recordings used")
