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

from dsp import CEILING, SR, band, bell, loudness, midi, onset, pitch, read, speed, true_peak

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


VCSL = "vcsl/"


def mix(*layers):
    """(seconds, dB, sound) layers on one track."""
    out = np.zeros(max(int(at * SR) + len(x) for at, _, x in layers))
    for at, db, x in layers:
        i = int(at * SR)
        out[i:i + len(x)] += x * 10 ** (db / 20)
    return out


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


# ---- Piano: one warm, felted upright ------------------------------------------------------------------------------
# F major with an added ninth; check is the C7 that wants to go home to it. Every key is a whole key press: the hammer
# and the string, then the damper falls and the recorded key release follows. Nothing else is laid under it.

KNIGHT = VCSL + "Chordophones/Zithers/Upright Piano, Knight/"  # its files are named an octave below the real pitch
EDGE = -6  # dB on the hammer's clack


def knight(folder, want, near=None):
    """The recording of the real note nearest to `want`, or of `near`, and the note it was played on."""
    found = [(midi(m[1]) + 12, file) for file in LOGGED if file.startswith(KNIGHT) and (m := re.match(folder + r"_rr1_(.*)\.wav", file[len(KNIGHT):]))]
    at, file = min(found, key=lambda k: abs(k[0] - (midi(near) if near else want)))
    assert abs(want - at) <= 1, f"{want} from {file}"  # never more than a semitone away
    return at, file


def press(name, layer, hold, tau, release=-12, edge=EDGE, near=None):
    """One key held for `hold` seconds. Layer 1 is soft, layer 2 firm; `release` is the key's own noise against the note."""
    want = midi(name)
    at, file = knight(f"Sustains/Player_vl{layer}", want, near)
    real, sure = pitch(recording(file), at)
    assert sure > 0.6 and abs(real - at) < 0.45, file
    x = speed(recording(file)[:int((hold + tau * 8 + 0.3) * SR)], want - real)
    x = level(x[max(0, onset(x, 0.05) - int(0.0004 * SR)):])
    n = int(0.03 * SR)
    strike = np.zeros(len(x))
    strike[:n] = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, n))
    x = x + (10 ** (edge / 20) - 1) * strike * band(x, 900)
    x *= np.exp(-np.maximum(np.arange(len(x)) / SR - hold, 0) / tau)
    at, file = knight("Releases/Player_rel", want)
    y = speed(recording(file), want - at)[:int(0.45 * SR)].copy()  # the string still rings in it, so it is tuned too
    y = level(y)
    k = int(0.002 * SR)
    y[:k] *= np.linspace(0, 1, k)
    y *= np.exp(-np.arange(len(y)) / SR / 0.13)
    return mix((0, 0, x[:int((hold + tau * 7) * SR)]), (hold, release, y))


def pedal_up():
    """The sustain pedal let go."""
    x = recording(KNIGHT + "Pedal/Off/Player_PedOff_002.wav")
    x = x[max(0, onset(x, 0.3) - int(0.004 * SR)):][:int(0.35 * SR)].copy()
    x[:80] *= np.linspace(0, 1, 80)
    return level(band(x * np.exp(-np.arange(len(x)) / SR / 0.09), 70, 2500))


def piano(event):
    def one(name, layer=1):
        return mix((0, 0, press(name, layer, .16, .06)))

    def taken(low, high):  # a firm low key with a soft fifth over it
        return mix((0, 0, press(low, 2, .13, .055, edge=-2)), (.003, -6, press(high, 1, .12, .05)))

    def step(a, b, gap):
        return mix((0, 0, press(a, 1, .12, .05)), (gap, 0, press(b, 1, .15, .055)))

    if event == "move":
        return [one("A3"), one("G3"), one("C4"), one("A3", 2)]
    if event == "capture":
        return [taken("F3", "C4"), taken("D3", "A3"), taken("G3", "D4")]
    if event == "castle":  # the king settles, the rook answers
        return [step("F3", "C4", .15), step("F3", "A3", .14)]
    # The cues are played like the moves: short felted keys, one gesture each, no rolled chords and no tunes.
    def key(name, at=0.0, db=0.0, layer=1, hold=.14, tau=.06, edge=EDGE):
        return (at, db, press(name, layer, hold, tau, edge=edge))

    if event == "promote":  # a key, and the same key an octave up
        return [mix(key("F3", 0, -1, 2), key("F4", .12, 0, 1, .2, .08, edge=0))]
    if event == "check":  # two firm keys at once, close enough to rub
        return [mix(key("G3", 0, 0, 2, .2, .08, edge=0), key("A3", .004, -1, 2, .2, .08, edge=0))]
    if event == "mate":  # the lowest keys, held until they die away
        return [mix(key("F3", 0, 0, 2, .7, .16, edge=-2), key("C3", .012, 0, 2, .7, .16, edge=-3), (.78, -10, pedal_up()))]
    if event == "draw":  # the same key twice
        return [mix(key("C4"), key("C4", .26))]
    if event == "correct":  # quick and up
        return [mix(key("C4", 0, -3, 1, .07, .04), key("F4", .09, 0, 1, .16, .07, edge=-2))]
    if event == "wrong":  # a low key twice, half muted
        return [mix(key("G3", 0, 0, 1, .06, .04, -9), key("F3", .15, 0, 1, .08, .045, -9))]
    if event == "hint":
        return [mix(key("C5", 0, 0, 1, .1, .05))]
    if event == "solved":  # two quick keys onto a held pair
        return [mix(key("F3", 0, -3, 1, .07, .04), key("C4", .09, -2, 1, .07, .04), key("F4", .18, 0, 1, .32, .11, edge=-3), key("A4", .183, -3, 1, .32, .11))]
    return [mix(key("F3", 0, -3, 1, .07, .04), key("C4", .09, -2, 1, .07, .04), key("F4", .18, -1, 1, .14, .06),
                key("F3", .56, 0, 2, .7, .16, edge=-2), key("C4", .566, -3, 1, .7, .16), key("A4", .572, -4, 1, .7, .16), (1.34, -11, pedal_up()))]


def warm(x, event, high, dip):
    """The master of Piano: low-mids up, clack down, a longer fade, and no rounding of peaks."""
    x = bell(bell(band(x, 60, high), 280, 2), 2600, dip)
    x = x[max(0, onset(x, 0.02) - int(0.0004 * SR)):]
    heard = np.abs(x) > np.abs(x).max() * 0.0012
    x = x[:len(x) - int(np.argmax(heard[::-1]))].copy()
    k = min(len(x) // 3, int(0.06 * SR))
    fade = 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, k))
    x[:16] *= np.linspace(0, 1, 16)
    x[-k:] *= fade
    x -= x.mean() * np.concatenate([np.linspace(0, 1, 40), np.ones(len(x) - 40 - k), fade])
    x *= 10 ** ((TARGET[event] - loudness(x)) / 20)
    return x * min(1, CEILING / true_peak(x))


# ---- Marble: polished marble set down on marble, and nothing else ---------------------------------------------------
# What says "marble" is one very sharp contact, a faint cool ring between 500 and 2000 Hz and a tiny second touch: no thud
# under it and no hiss over it. The cues are not music either: rhythm, and how bright or dull the contact is, tell them apart.

PIECE = "freesound/593486_preview.mp3"
STRIKES = [3.081, 2.161, .911, .189, 3.923, 5.266, 6.535, 10.256]  # where its hits are; 5 and 7 are the brightest


def marble(event):
    def strike(i, s=0.0, drop=9, ring=.08, low=480, high=2100, length=.16):
        """One contact as recorded; what follows, the marble's own bounce included, sinks to a ring `drop` dB below it."""
        x = recording(PIECE)[int((STRIKES[i] - .03) * SR):int((STRIKES[i] + length + .03) * SR)]
        x = band(speed(x, s), low, high, order=3)
        x = x[max(0, onset(x, .3) - 30):][:int(length * SR)]
        after = (np.arange(len(x)) / SR - .004).clip(0)
        x = x * 10 ** (-drop * (1 - np.exp(-after / .005)) / 20) * np.exp(-after / ring)
        x = band(np.tanh(2.2 * x / np.abs(x).max()), low / 2)  # the very tip rounded here, so that the master need not
        return level(shape(x, fade=.03))

    def bright(i, s=2.0, **how):  # the hard polished edge
        return strike(i, s, **{"low": 800, "high": 3000, "ring": .1, **how})

    def dull(i, s=-1.0, **how):  # the heavy underside
        return strike(i, s, **{"low": 300, "high": 1100, **how})

    if event == "move":
        return [mix((0, 0, strike(i, s))) for i, s in [(0, .3), (1, .6), (2, -1.2), (3, 0)]]
    if event == "capture":  # marble knocks marble, and lands
        return [mix((0, -2, strike(i, 1)), (.016, 0, strike(j, -1.5, 7, .08))) for i, j in [(5, 0), (7, 2), (6, 1)]]
    if event == "castle":
        return [mix((0, -1, strike(i, -.5)), (g, 0, strike(j, .5))) for i, j, g in [(0, 1, .105), (2, 0, .095)]]
    if event == "promote":  # a full landing that rings on, with its second touch
        return [mix((0, 0, strike(0, 1, 7, .12, high=2400, length=.3)), (.034, -6, bright(5, 1)), (.13, -3, bright(7, 2, length=.25)))]
    if event == "check":  # one bright, hard contact
        return [mix((0, 0, bright(7, 2, drop=7, high=2500, length=.25)), (.038, -7, bright(5, 0, high=2500, length=.25)))]
    if event == "mate":  # the king goes over: a knock, then it lands and settles, each touch sooner and softer
        return [mix((0, -3, bright(6, 1)), (.02, 0, dull(0, -2, drop=6, ring=.12, high=1600, length=.3)), (.24, -1, strike(2, -2, 7, .1)),
                    (.37, -6, strike(1, -1)), (.45, -10, strike(3, 0)), (.50, -14, strike(0, 1)))]
    if event == "draw":  # two equal touches
        return [mix((0, 0, strike(0, -1, 8, .1)), (.24, 0, strike(2, -1, 8, .1)))]
    if event == "correct":  # quick and up
        return [mix((0, -3, strike(1, 0)), (.085, 0, bright(5, 2)))]
    if event == "wrong":  # slower and down
        return [mix((0, 0, strike(2, -.5, 14, .04, 350, 1300)), (.14, 0, dull(0, -2, drop=14, ring=.04, high=900)))]
    if event == "hint":  # a fingertip
        return [mix((0, 0, bright(7, 1, drop=8)))]
    if event == "solved":  # three, climbing
        return [mix((0, -3, strike(0, -2)), (.095, -2, strike(1, 1)), (.19, 0, bright(5, 2, drop=7, length=.25)), (.228, -7, bright(7, 2, length=.25)))]
    # Cycle complete: the three of solved, then the last piece of the set, put down firmly.
    return [mix((0, -3, strike(0, -2)), (.095, -3, strike(1, 1)), (.19, -2, bright(5, 2)), (.285, -2, bright(7, 2)),
                (.56, 0, dull(0, -2, drop=6, ring=.12, high=1600, length=.3)), (.576, -2, bright(5, 0, drop=7, length=.3)), (.615, -8, bright(7, 1, length=.25)))]


# ---- Stone: Yunzi go stones on a wooden board, and a dropped stone --------------------------------------------------
# No notes: as in Marble, rhythm and how bright or dull a stone lands tell the cues apart.

GO, BOARD, STONE = "freesound/840425_preview.mp3", "freesound/588317_preview.mp3", "freesound/369981.wav"


def stone(event):
    def small(i, s=0.0):
        return hit(GO, [5.340, 9.240, 14.201, 18.430, 12.717, 23.310][i], .12, s, 110, 6500, tau=.025, hold=.03)

    def big(i, s=0.0):
        return hit(BOARD, [.136, 1.416, 2.758, 5.057, 6.206][i], .2, s, 90, 6000, tau=.04, hold=.05)

    def thud(i, s=0.0):  # only the body of the stone, not the wind around it
        return hit(STONE, [4.594, 13.163, 18.808, 24.512][i], .13, s, 130, 1600, tau=.03, hold=.03)

    def click(i, s=1.0):  # the stone's hard edge
        return hit(GO, [5.340, 9.240, 14.201, 18.430, 12.717, 23.310][i], .12, s, 500, 2600, tau=.03, hold=.03)

    def firm(b, t, at=0.0, db=0.0, s=-1.0):  # pressed down: the board and the stone's whole body
        return [(at, db, big(b, s)), (at, db - 3, thud(t, s))]

    if event == "move":
        return [mix((0, 0, small(i)), (.001, -4, thud(t, s))) for i, t, s in [(0, 2, 0), (1, 1, .6), (2, 2, -.7), (3, 1, 0)]]
    if event == "capture":  # stone against stone, then the board
        return [mix((0, -3, small(i, 1)), (.022, 0, big(b, -1)), (.022, -2, thud(t, -1))) for i, b, t in [(4, 0, 1), (5, 2, 3), (1, 4, 0)]]
    if event == "castle":
        return [mix((0, 0, small(i)), (0, -4, thud(2)), (g, -1, small(j, -1)), (g, -4, thud(1, -.5))) for i, j, g in [(0, 2, .13), (3, 4, .12)]]
    if event == "promote":  # set down firmly, then the new piece clicks into place
        return [mix(*firm(3, 2, s=.5), (.115, -1, click(1, 2)), (.15, -7, click(3, 1)))]
    if event == "check":  # one hard, bright stone
        return [mix((0, 0, click(4, 2)), (.002, -2, big(1, 1)), (.04, -7, click(2, 1)))]
    if event == "mate":  # a heavy stone goes over, and settles
        return [mix(*firm(2, 0, 0, 1, -2), (.20, -2, big(3, -1.5)), (.33, -6, small(0, -1)), (.42, -10, small(2)), (.48, -14, small(3, 1)))]
    if event == "draw":  # the same stone twice
        return [mix((0, 0, small(0, -1)), (0, -4, thud(2)), (.24, 0, small(3, -1)), (.24, -4, thud(1)))]
    if event == "correct":  # quick and up
        return [mix((0, -3, small(1, -1)), (.085, 0, click(4, 2)))]
    if event == "wrong":  # slower and down, on the dull side of the stone
        return [mix((0, 0, thud(1)), (.14, 0, thud(2, -2)))]
    if event == "hint":  # a fingertip
        return [mix((0, 0, click(3, 1)))]
    if event == "solved":  # three, climbing
        return [mix((0, -3, small(0, -2)), (0, -6, thud(2, -1)), (.095, -2, small(3, .5)), (.19, 0, click(4, 2)), (.225, -8, click(1, 2)))]
    # Cycle complete: climbing once more, then the last stone is pressed down.
    return [mix((0, -3, small(0, -2)), (.095, -3, small(3)), (.19, -2, click(1, 1)), (.285, -2, click(4, 2)), *firm(2, 0, .56, 1, -2), (.60, -6, click(2, 1)))]


# ---- Clockwork: typewriter, clock, winding spring, camera shutter ------------------------------------------------
# The machine only: no bells and no notes.

KEYS, WIND, CLOCK = "freesound/204465.wav", "freesound/336608.wav", "freesound/81973.wav"
SHUTTER = "freesound/151792.wav"


def clockwork(event):
    def key(i, s=-1.0, high=3600):  # felt under the key: the hard edge of the hammer is filtered off
        return hit(KEYS, [.490, 1.063, 1.285, 2.376, 2.661, 3.105, 3.905, 4.547][i], .1, s, 110, high, tau=.022, hold=.022)

    def ratchet(i, s=0.0):
        return hit(WIND, [2.629, 3.757, 3.884, 4.057, 4.311, .408][i], .03, s, 200, 2800, fade=.012)

    def tick(i):
        return hit(CLOCK, [.979, 1.334, 1.809, 2.165][i], .06, 0, 300, 4200, tau=.012, hold=.022)

    def shut(i, s=-2.0, high=2600):
        return hit(SHUTTER, [.374, .482][i], .06, s, 120, high, tau=.02, hold=.02)

    def click(i, s=1.0):  # a key with its hard edge left on
        return key(i, s, 4200)

    def wind(n, at, step, db):  # the spring, a tooth at a time, getting louder
        return [(at + k * step, db + k, ratchet(k % 5)) for k in range(n)]

    if event == "move":
        return [mix((0, 0, key(i))) for i in (0, 2, 3, 6)]
    if event == "capture":  # two parts of the machine meet
        return [mix((0, 0, key(i, -1.8)), (.030, -3, shut(n)), (.030, -3, key(j, -2, 2200))) for i, n, j in [(1, 0, 4), (4, 1, 5), (7, 0, 0)]]
    if event == "castle":
        return [mix((0, 0, key(i)), (g, -1, key(j, -1.6))) for i, j, g in [(0, 5, .125), (3, 7, .115)]]
    if event == "promote":  # wound up, and it catches
        return [mix(*wind(4, 0, .045, -11), (.19, 0, click(2)), (.19, -3, shut(0, -1)))]
    if event == "check":  # key and shutter snap together
        return [mix((0, 0, click(3, 2)), (0, -2, shut(1, 1, 3600)), (.045, -5, click(6, 2)))]
    if event == "mate":  # the last stroke, and the spring runs down
        return [mix((0, 1, key(1, -2)), (0, 0, shut(0, -2)), (.03, -2, key(4, -2, 2200)), *[(t, -5 - 1.5 * i, ratchet(i % 5, -i * .3)) for i, t in enumerate((.20, .28, .38, .50, .65, .84))])]
    if event == "draw":  # tick, tock, and nobody wins
        return [mix(*[(i * .24, 0 if i % 2 == 0 else -1, tick(i)) for i in range(4)])]
    if event == "correct":  # quick and up
        return [mix((0, -4, key(0, -1)), (.085, 0, click(3, 2)))]
    if event == "wrong":
        return [mix((0, 0, key(3, -2, 1500)), (.13, 0, key(6, -2, 1100)))]
    if event == "hint":  # one tick
        return [mix((0, 0, tick(0)))]
    if event == "solved":  # three, climbing
        return [mix((0, -3, key(0, -2, 2600)), (.095, -2, key(2, 0)), (.19, 0, click(3, 2)), (.19, -6, shut(1, 1, 3600)))]
    # Cycle complete: wound up all the way, then the carriage goes home.
    return [mix(*wind(8, 0, .055, -19), (.50, 0, key(1, -2)), (.50, 0, shut(0, -2)), (.53, -2, key(4, -2, 2200)), (.60, -5, click(3, 1)))]


# ---- Board: its cues only ----------------------------------------------------------------------------------------

TAP = "freesound/556387_tap.wav"  # the wooden board tap kiv already ships for Board


def knock(db_high=1800, semitones=0.0):
    return hit(TAP, 0.02, 0.09, semitones, 90, db_high, tau=0.02, hold=0.012)


CUES = ("draw", "correct", "wrong", "hint", "solved", "cycle")  # its piece sounds come from lib/audio/synth.dart


def board(event):
    """The wooden tap the pieces are made of, and nothing else: rhythm, and how bright or dull the wood is struck."""
    def plain(s=0.0):
        return knock(2400, s)

    def bright(s=2.0):
        return hit(TAP, .02, .09, s, 600, 5000, tau=.025, hold=.014)

    def dull(s=-1.5, high=900):
        return hit(TAP, .02, .1, s, 80, high, tau=.03, hold=.02)

    if event == "draw":  # the same tap twice
        return [mix((0, 0, plain(-1)), (0, -3, dull(-1)), (.24, 0, plain(-1.2)), (.24, -3, dull(-1)))]
    if event == "correct":  # quick and up
        return [mix((0, -3, plain(-1)), (.085, 0, bright()))]
    if event == "wrong":  # slower and down
        return [mix((0, 0, dull(-.5, 1200)), (.14, 0, dull(-2, 800)))]
    if event == "hint":  # a fingertip
        return [mix((0, 0, bright(1)))]
    if event == "solved":  # three, climbing
        return [mix((0, -3, plain(-2)), (0, -5, dull(-2)), (.095, -2, plain(0)), (.19, 0, bright()))]
    # Cycle complete: climbing once more, then one firm piece.
    return [mix((0, -3, plain(-2)), (.095, -3, plain(0)), (.19, -2, bright(1)), (.285, -2, bright(2)), (.56, 1, dull(-2, 1100)), (.56, -1, plain(-1)), (.595, -8, bright(0)))]


THEMES = {"board": (board, 7000, -2), "piano": (piano, 3800, -3), "marble": (marble, 7000, -2), "stone": (stone, 7500, -3), "clockwork": (clockwork, 6500, -5)}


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
                save(folder / f"{event}_{i + 1}.wav", (warm if theme == "piano" else master)(x, event, high, dip))
    if len(sys.argv) == 1:
        (ROOT / "build").mkdir(exist_ok=True)
        (ROOT / "build" / "sound-used.txt").write_text("\n".join(f"{f}\t{' '.join(sorted(e))}" for f, e in sorted(used.items())), encoding="utf8")
        print(len(used), "recordings used")
