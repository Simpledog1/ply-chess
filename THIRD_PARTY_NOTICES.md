# Third-party notices

kiv's own source code is Copyright (c) 2026 Simpledog1 and released under
the GNU GPL version 3 or later (see `LICENSE` and `NOTICE`; versions up to
1.8.0 were offered under the MIT License, as `NOTICE` explains). kiv also
bundles or links the third-party components below, which keep their own
authors and licenses. Several are
licensed under the GNU GPL, so **the distributed app (Windows installer or
Android APK) as a whole is covered by the GNU GPL version 3**. Its complete
source is this repository plus the upstream sources referenced below.

The in-app "Licenses and credits" page (Settings → About) shows the full
license text of every bundled component.

## Stockfish 19 — chess engine

- Version: Stockfish 19, release tag `sf_19`, commit
  `edb0d9db6731067ec50ce619ff372b463bc4dd5d`
- Binaries, from <https://github.com/official-stockfish/Stockfish/releases/tag/sf_19>:
  - Windows: `stockfish-windows-x86-64-universal.exe`
    (archive SHA-256 `3c8bf1f9ea66a09350a40df4f632288285ac206d99f33ab5842c408fc30b48a7`,
    binary SHA-256 `45bc8e4969147db9c2eb533810637994619bff0eacc81ccfd9854394901bcbd0`),
    installed unmodified as `stockfish\stockfish.exe` next to `kiv.exe`,
    together with the release's `Copying.txt`, `AUTHORS`, README and complete
    `src` folder.
  - Android: `stockfish-android-arm64-universal`
    (archive SHA-256 `ebb24051aa4a222b4daaf049b882ecf1163d370c128fe02316602643f4d5e426`,
    binary SHA-256 `ffd8fc2004d3d19f9fdab95d84c92709aea92e8d3af405eda0b281b23cf1daf8`),
    packaged unmodified as `lib/arm64-v8a/libstockfish.so`.
- It runs as a separate process and kiv talks to it over the UCI protocol.
- License: GNU GPL v3 (`LICENSES/GPL-3.0.txt`). Copyright the Stockfish
  developers (see the `AUTHORS` file in the release).
- Corresponding source: the same release tag on GitHub; the release archive
  that the build downloads also contains the complete source (`stockfish/src`).
  The embedded NNUE network (`nn-1a298aa575a0.nnue`) is part of that release.

## Cburnett chess pieces — artwork

- Author: Colin M. L. Burnett (Cburnett)
- Files: the twelve SVGs in `assets/pieces/cburnett/`, unmodified copies from
  <https://github.com/lichess-org/lila/tree/5b44d719ec5913dd62aa965f4b8d21e60a00c2c1/public/piece/cburnett>
- License: GNU GPL v2 or later (`LICENSES/GPL-2.0.txt`), as stated in Lichess's
  `COPYING.md`. The original drawings on Wikimedia Commons are offered by the
  author under GFDL 1.2+, CC BY-SA 3.0, BSD or GPLv2+ (user's choice).

The Voxel and Shogun sets are kiv's own work, drawn by
`tool/build_voxel_pieces.py`.

## Opening names

- Source: <https://github.com/lichess-org/chess-openings> at commit
  `a6189a30dc273ccb21fc2536a9a2fefd5592a67a` (files `a.tsv`–`e.tsv`,
  unmodified, in `assets/openings/`)
- License: CC0 1.0 (public domain dedication)

## Training puzzles

- Source: the Lichess open puzzle database,
  <https://database.lichess.org/#puzzles> (`lichess_db_puzzle.csv.zst`,
  export of 2026-11-01, SHA-256
  `7b0d235fa40cfd7fdb7df1fec56a96b3b6ee1496b32ed2eb05be90d0ebf94253`; later
  top-ups used the export of 2026-12-01 with 6,217,718 puzzles, SHA-256
  `5ca83388981ff2f480ebc2e18f532bef820ec89312ec0583cd5c19a9d52ef12a`).
- License: CC0 1.0 ("Database exports are released under the Creative
  Commons CC0 license"), so the sample may be redistributed.
- `assets/puzzles/lichess_starter.csv` holds 8,323 puzzles: 7,938 of the
  6,193,530 in the 2026-11-01 export, plus 385 from the 2026-12-01 export for
  the rarest themes.
- `assets/puzzles/lichess_genres.csv` holds 30,447 more from the 2026-12-01
  export, so that every theme has at least 1,000 in the two files together.
  Looser quality limits (rating deviation ≤ 120, popularity ≥ 50, 100 plays)
  were needed for under-promotion, castling, equality and the Balestra,
  Vukovic, Boden's and double-bishop mates.
- In both files the rows are unmodified (the OpeningTags and DailyDate columns
  are left empty), chosen by `tool/build_puzzle_pack.js`: otherwise
  well-established puzzles (rating deviation ≤ 80, popularity ≥ 85, at least
  1,000 plays; slightly relaxed from 2500 up) with at most five player moves,
  spread over 100-point rating bands from 600 to 2800 and over tactical
  themes.
- Puzzles downloaded in the app come from the Lichess puzzle API
  (`lichess.org/api/puzzle/batch`), from the same database.

## Online services (optional)

Loading games by username calls the public APIs of Chess.com
(`api.chess.com/pub`) and Lichess (`lichess.org/api`). No account or key is
used, and nothing is sent except usernames: the one you enter, and those of
the two players in a game from that site, to show their public profiles and
pictures. kiv is not affiliated with either site.

## Fonts and sounds

- **Roboto** (Regular, Medium, Bold), copied from the Flutter SDK, Apache
  License 2.0 (`assets/fonts/LICENSE-Roboto.txt`).
- **Recorded sounds** (the Piano, Strings, Stone and Clockwork themes, and the
  draw and puzzle cues of Board; `assets/sounds`): cut from recordings released under Creative Commons 0:
  [VCSL](https://github.com/sgossner/VCSL) and
  [VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE) by
  Versilian Studios, [Cithara Barbarica](https://github.com/sfzinstruments/cithara-barbarica)
  by Karoryfer Samples, and Freesound recordings [151792](https://freesound.org/s/151792/) by JamesMontour,
  [204465](https://freesound.org/s/204465/) by NHumphrey,
  [221515](https://freesound.org/s/221515/) by AlaskaRobotics,
  [336608](https://freesound.org/s/336608/) by Anthousai,
  [369981](https://freesound.org/s/369981/) by northern87,
  [42137](https://freesound.org/s/42137/) by fauxpress,
  [556387](https://freesound.org/s/556387/) by zachrau,
  [588317](https://freesound.org/s/588317/) by billhails2,
  [81973](https://freesound.org/s/81973/) by Monkay,
  [840425](https://freesound.org/s/840425/) by Hongsungbock.
  `SOURCES.md` says what each is used for, and
  `tool/sounds/recordings.csv` lists every file with its checksum.
- **Board's piece sounds:** made by kiv's own code
  (`lib/audio/synth.dart`) and covered by kiv's own license
  (GPL-3.0-or-later), except its
  piece tap: a short cut from
  [Moving piece on a boardgame](https://freesound.org/s/556387/) by zachrau,
  released under Creative Commons 0 (`lib/audio/wood_tap.dart`). The code
  filters, trims and re-pitches that tap for the piece, check, promotion and
  checkmate sounds, and adds a quiet low resonance under moves, captures and
  castling. No audio from Lichess or Chess.com is included. (For reference, Lichess's
  `COPYING.md` lists its standard sounds as non-free and several other sets
  as AGPLv3+.)

## Microsoft Visual C++ runtime

The Windows installer places Microsoft's Visual C++ runtime DLLs
(`msvcp140*.dll`, `vcruntime140*.dll`, `concrt140.dll`) next to `kiv.exe`,
unmodified, as permitted by the Visual Studio licence terms for
redistributable code.

## Audio engine

- [flutter_soloud](https://pub.dev/packages/flutter_soloud) 5.5.2, MIT. It
  builds [SoLoud](https://solhsa.com/soloud/) (zlib/libpng license) and
  [Signalsmith Stretch](https://github.com/Signalsmith-Audio) (MIT) into the
  app. The optional Ogg, Vorbis, Opus and FLAC codecs are not included.

## Dart / Flutter packages

| Package | License | Notes |
|---|---|---|
| [dartchess](https://pub.dev/packages/dartchess) 0.14.0 | GPL-3.0 | Chess rules, SAN, FEN, PGN (by the Lichess developers) |
| [flutter_svg](https://pub.dev/packages/flutter_svg) | MIT | Renders the piece SVGs |
| [file_picker](https://pub.dev/packages/file_picker) | MIT | PGN open/save through the system file dialogs |
| [path_provider](https://pub.dev/packages/path_provider) | BSD-3-Clause | App storage directory |
| [tray_manager](https://pub.dev/packages/tray_manager) | MIT | Icon next to the Windows clock |
| [Flutter](https://flutter.dev) SDK | BSD-3-Clause | Includes Roboto and Material Icons fonts (Apache-2.0) |

Transitive dependencies and their licenses are listed in `pubspec.lock` and
on the in-app licenses page.

## Methods (not code)

- Win-percentage curve, move accuracy formula and default
  inaccuracy/mistake/blunder thresholds follow the formulas published in the
  Lichess source code (lila). They are re-implemented here; no Lichess code is
  copied.

## Windows installer

The Windows installer is built with [Inno Setup](https://jrsoftware.org/isinfo.php);
the installer program it produces contains only kiv's files and Inno Setup's
own installer runtime, distributed under the Inno Setup license.
