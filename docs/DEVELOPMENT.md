# Developing Ply

Notes for people who want to build Ply or understand how it works inside.
For using the app, see the [README](../README.md). Puzzle Training has its
own document: [TRAINING.md](TRAINING.md).

## Build from source

Requirements: Flutter 3.47+, Visual Studio 2022 (or Build Tools) with
"Desktop development with C++", Windows **Developer Mode** turned on
(Flutter needs symlinks for plugins), and internet for the first build.

```bash
flutter pub get
flutter build windows --release
```

The app is written to `build\windows\x64\runner\Release\`. CMake downloads
`stockfish-windows-x86-64-universal.zip` from the official `sf_19` release,
checks the archive and binary SHA-256, and installs the unmodified binary as
`stockfish\stockfish.exe` with its license, authors and source.

Installer (needs [Inno Setup 6](https://jrsoftware.org/isinfo.php)):

```bash
ISCC.exe installer\ply.iss
```

Output: `build\installer\Ply-Setup-1.10.0.exe`.

**Android** (arm64, Android 10+): `flutter build apk --release
--target-platform android-arm64`; Gradle downloads and verifies the official
Stockfish 19 Android binary. On phones and narrow windows Ply uses a
single-column layout with a bottom navigation bar.

### Tests

```bash
flutter analyze
flutter test
```

Covers chess rules (castling, en passant, promotion, mate, stalemate), FEN
and PGN parsing and malformed input, UCI parsing and engine lifecycle
(handshake, stop, superseded searches, crash, timeout), evaluation
perspective, all classification rules and learning points, username
validation and profile keys, paged Lichess/Chess.com retrieval and every
error path against recorded-style fixtures, profile memory, history on/off
and deletion, and an end-to-end desktop flow (choose site, enter username,
load games, analyse with a scripted engine, jump to the blunder from the
inline review, try a what-if move and return to the game, shut the engine
down), and what-if behaviour: the game and review stay unchanged, undo,
perspective of Black's moves, forced moves and mate scores, no rating
without analysis, and stale engine results that cannot reach a newer
position. Puzzle Training has its own tests (puzzle parsing and validation,
the whole starter pack, the solver, collections, cycles, persistence,
statistics, recommendations, downloads and a UI flow); see
[TRAINING.md](TRAINING.md#tests).

Optional checks, skipped unless enabled:

```bash
# Real Stockfish
STOCKFISH_PATH=build/windows/x64/runner/Release/stockfish/stockfish.exe flutter test test/stockfish_integration_test.dart
# Live Lichess and Chess.com APIs
PLY_ONLINE=1 flutter test test/online_live_test.dart
# Regenerate screenshots / the Windows icon
PLY_RENDER_DIR=docs/screenshots STOCKFISH_PATH=... flutter test test/render_screens_test.dart
PLY_ICON_OUT=windows/runner/resources/app_icon.ico flutter test test/make_icon_test.dart
```

```
lib/
  chess/       game model on dartchess: moves, FEN, PGN
  engine/      UCI client (uci.dart) and the Stockfish process service
  analysis/    evaluation, classification, learning points, openings, insights
  online/      Lichess / Chess.com paged retrieval, games browser, player profiles
  training/    Woodpecker puzzle training (see TRAINING.md)
  library/     lessons and PGN studies
  audio/       generated sound themes and playback
  storage/     settings and profiles, optional local history
  ui/          board, desktop and phone layouts, screens
windows/       Flutter Windows runner + Stockfish bundling (CMake)
installer/     Inno Setup script
```

## How the analysis works

Stockfish reports a score for the side to move. Ply converts every score to
White's perspective, then to White's winning chance with the Lichess curve

    win% = 50 + 50 × (2 / (1 + e^(−0.00368208 × cp)) − 1)      (cp clamped to ±1000; mate = 0% or 100%)

Every position of the game is searched at the same fixed depth with two
lines, so before/after values are comparable. A move's **loss** is the drop
in the *mover's* winning chance.

| Class | Rule |
|---|---|
| Theory | Every position up to this move is in the Lichess opening list |
| Brilliant | Stockfish's first choice that gives up material (a piece the opponent can take for less than it is worth) while not losing (win% after ≥ 45) and not already totally winning (≤ 95) |
| Critical | Stockfish's first choice, and its second choice is at least 10 win% worse |
| Best | Stockfish's first choice |
| Excellent | loss < 2 |
| Good | loss 2–5 |
| Inaccuracy | loss ≥ 5 |
| Mistake | loss ≥ 10 |
| Blunder | loss ≥ 15 |
| Forced | the only legal move |

Inaccuracy, mistake and blunder thresholds are Lichess's defaults and can be
changed in Settings. They are a convention, not a universal standard.
Because the comparison is in winning chances, a move in an already lost (or
already won) position costs little, and a forced move is never an error.

**What-if moves** use exactly the same rule. Ply reuses the stored analysis
of every position the line shares with the game and searches only the new
positions, at the review's depth with two lines, in the background. Results
are kept per position (FEN + depth), so revisiting a position costs nothing
and a result can never be shown for the wrong position; moving on stops the
outdated search. A move is only rated once both positions around it are
analysed; until then Ply says it is checking (or that the game is not
analysed yet) instead of guessing. The plain-language words for evaluations
("White is better", "about equal") are Ply's own rough cut-offs (0.4, 1.2 and
3 pawns). Checkmate, stalemate and insufficient material are
decided by the rules, not the engine. Move accuracy uses the Lichess formula
`103.1668 × e^(−0.04354 × loss) − 3.1669 + 1`; game accuracy is the plain
average over your moves, leaving out book and forced moves.

**Learning points** come only from moves the engine flagged, each with a
concrete reason from the engine's lines: missed or allowed forced mate,
back-rank mate (the mate lands on your first rank), a piece left hanging (the
engine's reply wins it), a missed fork (the best move attacks two valuable
targets), other missed tactics, king safety (the reply starts with a check),
a missed defensive or drawing resource, a winning position that slipped, a
poor exchange, and opening errors.

**Limits of these numbers:** they depend on depth (14 is quick, not a full
server analysis), every move counts the same, multi-threaded searches vary a
little between runs, and they are not comparable with Chess.com or Lichess
accuracy. Brilliant uses a simple material check, not a full exchange
calculation; tactic and fork detection are heuristics. Explanations are
assembled from Stockfish's moves and lines, not written by a language model.

## Where games come from

- **Lichess:** the documented game export API (`/api/games/user/{name}`) in
  PGN, 20 games per page (configurable), standard chess only (rated and
  casual). Older pages use the `until` timestamp of the last game. The
  account is checked first with `/api/user/{name}`.
- **Chess.com:** the Published-Data API: the profile (`/pub/player/{name}`),
  the list of monthly archives, and then only as many recent months as
  needed for the page. Variants (Chess960 etc.) are skipped.
- Results are cached in memory for 10 minutes. Requests time out after 20
  seconds and can be cancelled. Unknown users, closed accounts, rate limits
  (HTTP 429), site outages and no internet each get a plain message, and a
  failed request never shows stale or invented games.
- Only **public** games are available. If a profile's games cannot be
  loaded, paste the PGN or open a PGN file instead.

## Notes

- `Ply.exe` links to the Microsoft Visual C++ runtime (`VCRUNTIME140.dll`,
  `MSVCP140.dll`), which the installer does not currently include.
- The Android build has not been checked on a device since the Windows work
  began, so it is not offered to users yet.
- `flutter_soloud` is built without the optional Xiph codecs (see
  `pubspec.yaml`). To check the real audio engine loads every sound:
  `PLY_AUDIO=1 flutter test test/audio_engine_test.dart`.
