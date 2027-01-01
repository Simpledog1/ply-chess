# Where kiv's sounds come from

The Piano, Strings, Stone and Clockwork sound themes, and the draw and puzzle cues of Board, are cut from real
recordings. Every one is dedicated to the
public domain under [Creative Commons 0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), so none of them
requires credit; it is given anyway. The licences were read on each source page on 30 December 2026.

The unedited recordings are in `tool/sounds/originals`; they are not part of the installed app.
`tool/sounds/recordings.csv` lists every file with its page, licence and SHA-256 checksum.
`tool/sounds/spare` holds more CC0 recordings that no sound uses yet, listed the same way in `tool/sounds/spare.csv`
(licences read on 1 January 2027).
To use one, move the file to `originals` and its line to `recordings.csv`.
`tool/sounds/build_themes.py` makes the finished WAV files in `assets/sounds` from them: it cuts, mixes, filters,
levels and re-pitches (by tape speed, about two semitones at most). It contains no oscillator and no noise
generator, and it stops if a recording is missing or changed. `tool/sounds/check_themes.py` measures the result.

## Instruments

| Theme | Instrument | Library | Revision | Files |
|---|---|---|---|---|
| Clockwork | Glockenspiel, medium mallets | [VCSL](https://github.com/sgossner/VCSL) | `c1ea7bcc3c73` | 4 |
| Piano | Knight upright piano | [VCSL](https://github.com/sgossner/VCSL) | `c1ea7bcc3c73` | 25 |
| Stone | Vibraphone, soft mallets | [VCSL](https://github.com/sgossner/VCSL) | `c1ea7bcc3c73` | 10 |
| Strings, Board | Cello section, plucked | [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) | `440300901dfe` | 5 |
| Strings, Board | Concert harp | [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) | `440300901dfe` | 10 |
| Strings | Metal-string lyre, muted, finger | [Cithara Barbarica](https://github.com/sfzinstruments/cithara-barbarica) | `a47c10dc4a26` | 6 |
| Strings | Metal-string lyre, muted, nail | [Cithara Barbarica](https://github.com/sfzinstruments/cithara-barbarica) | `a47c10dc4a26` | 7 |

VCSL and VSCO 2 are by Versilian Studios; the Knight piano was sampled by Simon Dalzell of Ivy Audio. Cithara
Barbarica is by Karoryfer Samples.

## Single recordings

| Freesound ID | Title | Author | Used for |
|---|---|---|---|
| [151792](https://freesound.org/s/151792/) | Focal TLR 35mm Camera - 1/15sec Shutter | JamesMontour | Clockwork: captures |
| [204465](https://freesound.org/s/204465/) | typewriter at work | NHumphrey | Clockwork: moves, captures, castling |
| [221515](https://freesound.org/s/221515/) | service bell ring | AlaskaRobotics | Clockwork: check, cycle complete |
| [336608](https://freesound.org/s/336608/) | music box - wind up 01 | Anthousai | Clockwork: the winding clicks |
| [369981](https://freesound.org/s/369981/) | Stone dropping to ground | northern87 | Stone: the low body under the hits |
| [42137](https://freesound.org/s/42137/) | Old Scots Clock - Single Ring | fauxpress | Clockwork: checkmate |
| [556387](https://freesound.org/s/556387/) | Moving piece on a boardgame | zachrau | Board: the piece sounds, and the tap in its cues; Piano: the wooden knock of the key |
| [588317](https://freesound.org/s/588317/) | GoStoneSounds (its public MP3 preview) | billhails2 | Stone: captures, check, checkmate |
| [81973](https://freesound.org/s/81973/) | ticking clock 2 | Monkay | Clockwork: draw |
| [840425](https://freesound.org/s/840425/) | baduk2 (its public MP3 preview) | Hongsungbock | Stone: moves, castling, strikes of the cues |

Except for the two previews and the board tap, the Freesound recordings were taken from their 44.1 kHz copies in the
[FSD50K](https://zenodo.org/records/4060432) dataset.

## Board

Board's draw, right, wrong, hint, solved and cycle-complete cues are cut from the same recordings: the plucked cellos,
the concert harp and the wooden tap 556387.

Its piece sounds (move, capture, castling, promotion, check, checkmate) are made in the app by `lib/audio/synth.dart`
from that tap (`lib/audio/wood_tap.dart`). Under a move, a capture and castling the code adds a quiet, low resonance of
the board; that is the only generated tone left in kiv.
