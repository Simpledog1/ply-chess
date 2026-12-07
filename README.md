# Ply

**Every move teaches.**

Ply is a post-game chess analysis app for Windows (and Android). Pick Lichess
or Chess.com, type a username, open one of the recent games, and let
Stockfish 19, running on your own PC, find the mistakes, the better moves and
what to learn from them. No account, no subscription, no cloud.

![Ply on Windows: the board on the left and the Game Analysis report on the right](docs/screenshots/desktop_report.png)

![The Analysis view: the rating of the shown move, the best move now, and the moves](docs/screenshots/desktop_analyze.png)

![Trying your own move: Ply checks it with Stockfish and labels it as a what-if](docs/screenshots/desktop_whatif.png)

<sub>Screenshots are rendered from Ply's real widget tree with a real
Stockfish 19 analysis (`test/render_screens_test.dart`). The game is Morphy's
1858 "Opera Game".</sub>

## Install on Windows

1. Download `Ply-Setup-1.5.0.exe` (or the portable
   `Ply-1.5.0-windows-x64-portable.zip`).
2. Run the installer. It installs for your user only, needs no administrator
   rights, adds Ply to the Start menu and optionally to the desktop.
   *Portable zip:* unzip anywhere and run `Ply\Ply.exe`.
3. Windows SmartScreen may warn that the app is unrecognised, because it is
   not code-signed. Choose **More info → Run anyway**.

Requirements: 64-bit Windows 10 or 11. Nothing else to install: Stockfish is
included.

**Update:** run the newer `Ply-Setup-x.y.z.exe`; it replaces the old version
and keeps your settings and history.
**Uninstall:** Windows Settings → Apps → Installed apps → Ply → Uninstall.
Your settings and any saved history stay in `%APPDATA%\Simpledog1\Ply`; delete
them first in Ply (Settings → Profiles & privacy) or remove that folder.

## Using Ply

The sections (Analyze, Training, Library, History, Insights, Settings) are
in a rail on the left. The Analyze screen has two parts: **the board**, as
large as the window allows, with a card for each player (name, rating,
captured pieces, whose turn it is) above and below it; and the **Game
Analysis** panel on the right. The panel has a row of tools (your games,
analyse, flip, settings, share, save, more), a **Report | Analysis** switch,
and the move buttons at the bottom. For games from Chess.com or Lichess the
player cards show the players' public profiles, and the games view shows the
loaded account's picture and current ratings.

1. In the panel's **Your games** view (shown at start, and behind the back
   arrow at any time), **choose the site** (Lichess or Chess.com), **type a
   username** and press Enter or **Load games**. The recent public games
   appear below, newest first; **Load more** fetches older ones. Usernames
   you used before are suggested as you type. Paste PGN, Open PGN and FEN
   are at the bottom of the same view.
2. **Click a game.** The board turns to your side when the username played
   in it, and the panel shows the game's **Report**.
3. Press **Analyse game**. Stockfish checks every position at the same depth
   (14 by default: a few seconds to a minute on a typical PC). You can keep
   browsing while it works; results appear as they come in.
4. **Report** summarises the game:
   - a **winning-chances graph**: the line marks the shown move, dots mark
     inaccuracies, mistakes and blunders, and clicking jumps to that move;
   - each player's **accuracy** (White on the light cell, Black on the dark);
   - a **classification table** with each player's count of Brilliant,
     Critical, Best, Excellent, Good, Inaccuracy, Mistake, Blunder, Theory
     (and Forced, when it occurred); click a count to go to that player's
     next move of that kind;
   - **key moments**, moves worth recognising and **learning points**
     (missed tactics, hanging pieces, back-rank mates, missed defences…),
     each linked to its position. The refresh tool runs a **deeper review**
     at depth 20 when you have time.
5. **Analysis** works move by move:
   - **the move card** rates the shown move in plain words, with the
     evaluation before → after, Stockfish's move (**Show line** plays it out
     on the board) and what follows;
   - **Best for … now** gives Stockfish's move and line for the position on
     the board, and how the game's own move compared;
   - the **live engine** switch and **the move list**, which marks
     inaccuracies, mistakes, blunders and standout moves with their symbol
     (`?!`, `?`, `??`, `!`, `!!`).
6. **Try your own moves.** Move a piece on the board of a loaded game and
   Ply starts a **what-if line** (the panel switches to Analysis): the game
   itself, its report and its graph stay untouched. The move card shows
   "Checking your move…" at once, then the rating, labelled *Your what-if
   move*. The line appears in the move list, in an amber block right under
   the game move it branches from; click any of its moves to show that
   position. **Undo** (Backspace) takes the last move back, **Back to game**
   (Esc) returns to where you left the game.
7. Close the window when you are done.

You can also share or export the analysed game as PGN (share tool).

On a new board or a FEN position (no moves yet) the board edits the game
itself, and each move you play is checked the same way. Once you analyse
it, further moves become what-ifs.

**Keyboard:** ← / → previous / next move · Home / End (or ↑ / ↓) first / last ·
F flip the board · Space play through the game · E engine on/off ·
Backspace take back a what-if move · Esc back to the game.

Live engine analysis of the current position (the **Live engine** switch) shows
the evaluation, up to five lines and suggestion arrows. Depth, number of
lines, time limit and arrows are in the gear (Analysis Settings).

## Puzzle Training (Woodpecker method)

![Puzzle Training: solving a puzzle from the current collection](docs/screenshots/training_solved.png)

The **Training** tab turns Ply into a tactics trainer based on the
Woodpecker method: solve the same set of puzzles three times, so the
patterns become automatic.

1. **Set up** (once): optionally enter your rating and where it is from
   (Lichess, Chess.com, FIDE, other), choose the collection size (50, 100 or
   200 puzzles; 100 recommended), what happens after a wrong move (**let me
   try again**, the default, or **show the solution**) and whether hints are
   allowed.
2. **Calibration**: 12 quick puzzles that adapt to your answers and give a
   first estimate of your puzzle level (or skip it and start from your
   rating).
3. **Your collection**: Ply previews it first: the difficulty range, how
   many puzzles are general and how many target weak themes (only once
   enough results show them), and the themes inside. Puzzles are mixed:
   themes and difficulty are interleaved, never easiest to hardest.
4. **Three cycles**: solve the whole collection, then the same puzzles
   again in a new order, twice. The dashboard shows the cycle, progress,
   first-try accuracy, average time and puzzles you have provisionally
   mastered. Close Ply at any time; **Continue training** resumes at the
   same puzzle.
5. **While solving**: the board is yours; Ply plays the opponent's replies.
   Every move gets feedback: a correct move turns green with a tick; a
   wrong one stays on the board for a moment in red with a cross and a
   short shake, "Incorrect move. Try again." appears, and the piece goes
   back (with **show the solution** selected, the solution is played out
   move by move instead). **Hint** (theme, then the piece, then the move),
   **Reset**, **Solution** and **Skip** are on the right. After each puzzle
   you see whether you solved it first try, the tactical idea, the full
   solution, your time, mistakes and hints. Optional sound effects are in
   Training settings.
6. **Results** after every cycle compare cycles and themes. After the third
   cycle Ply summarises what improved and what is still hard, explains how
   the next collection changes (a little harder, the same, or easier, from
   your first-try accuracy and speed), and builds it from new puzzles.
   Earlier collections stay in the history.

**Puzzles** come from the Lichess open puzzle database (CC0). Ply includes
7,938 well-established puzzles from ratings 600 to 2800, so training works
offline from the start. The cloud icon downloads more from Lichess (by
theme, 100–500 at a time) or imports a decompressed Lichess puzzle CSV;
every puzzle is checked move by move before it is added.

Details for maintainers (data format, the recommendation rules and their
numbers, rebuilding the puzzle pack) are in
[docs/TRAINING.md](docs/TRAINING.md).

## Chess Library

![The Chess Library](docs/screenshots/library.png)

Eight short tactics lessons (loose pieces, fork, pin, skewer, discovered
attack, back-rank mate, deflection, mate in two). Each has an explanation
and four positions to solve on the board; your progress is saved. The
positions come from the bundled Lichess puzzles (CC0).

**Open a PGN study** reads any annotated PGN: the main line with the
author's comments, game by game. Side variations are not shown.

## Sound and appearance

Moves, captures, castling, promotion, check, mate, draws and puzzle results
each have their own sound. **Settings → Sound** has the on/off switch,
master and effect volume, six themes (Classic, Wooden, Electronic, Piano,
Retro, Futuristic) with preview buttons, and switches per category. Sounds
are on by default; stepping through a game's history is silent. Ply
generates the sounds itself, so there are no third-party recordings.

**Settings → Appearance** has light and dark themes, four board colour
styles and board coordinates.

## Your data: profiles and local history

- A **profile** is a site plus a username (`Lichess · magnus` and
  `Chess.com · magnus` are different profiles). Ply remembers the usernames
  you use, but a username only tells Ply whose *public* games to load; it does
  not prove the account is yours.
- **Local history is off by default.** Games you load and the analysis you
  run stay in memory and are gone when Ply closes.
- Turn it on in **Settings → Profiles & privacy** (or when you press the save
  button) to keep reviewed games on this PC: the game (PGN), date, players,
  time control, result, opening, move-by-move evaluations and classifications.
  This feeds **History** and **Insights**, which aggregate your mistakes over
  several games and only call something recurring with enough evidence
  (at least 3 games out of 5 or more reviewed). The History screen always
  says whether local history is on.
- **Delete:** Settings → Profiles & privacy → the bin icon next to a profile
  removes that username and all its saved games; **Delete all local history**
  removes every saved game. Settings (preferences, usernames) and game records
  are kept in separate files.
- Location: `%APPDATA%\Simpledog1\Ply` (`settings.json`, `ply_data.json`,
  and for Puzzle Training `training.json` and `puzzles.json`). Nothing is
  written to the installation folder.

**Player pictures.** When you open a game that came from Chess.com or
Lichess (its PGN says so), Ply looks up both players' public profiles:
picture (Chess.com), title, published name and current ratings. Profiles are
requested one at a time, reused for a day, and cached in `profiles.json` and
`avatars` so they also show offline; delete them in Settings → Profiles &
privacy. Other PGNs and local games get a neutral picture and no lookup.

**Privacy.** Ply has no accounts, no telemetry and no server. The only
network requests go to the official Lichess and Chess.com public APIs and to
the picture addresses Chess.com returns. They send usernames: the one you
entered, and those of the two players in a game from that site. Ply never
asks for passwords, cookies or API tokens. Ply is independent and not
affiliated with Lichess, Chess.com or the Stockfish project.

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

## Troubleshooting

- **"No Lichess/Chess.com player named …"**: check the spelling and the site
  switch. The account must exist and be public.
- **"… is rate-limiting requests"**: the site asked Ply to slow down; wait a
  minute.
- **"No internet connection"**: loading games needs the internet; analysis,
  PGN files and history work offline.
- **"Stockfish is missing from the Ply folder"**: an antivirus may have
  quarantined `stockfish\stockfish.exe`; restore it or reinstall Ply.
- **Analysis is slow**: lower the analysis depth in the gear menu, or raise
  Threads in Settings → Engine.
- **Check the engine**: Settings → Engine → Check engine runs a short search
  and reports Stockfish's speed.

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

Output: `build\installer\Ply-Setup-1.5.0.exe`.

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
[docs/TRAINING.md](docs/TRAINING.md#tests).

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
  online/      Lichess / Chess.com paged retrieval, games browser
  storage/     settings and profiles, optional local history
  ui/          board, desktop and phone layouts, screens
windows/       Flutter Windows runner + Stockfish bundling (CMake)
installer/     Inno Setup script
```

## Known limitations

- The installer is not code-signed, so SmartScreen warns on first run.
- Windows x64 only (Windows on ARM runs it through x64 emulation).
- Only public games; Ply keeps the mainline of a game (side variations and
  PGN comments are dropped on import; analysis is added on export).
- Standard chess only; no Chess960 or other variants.
- What-if lines are kept in memory only: they are not saved to history or
  exported, and only one line is kept at a time (playing a different move
  earlier replaces it).
- Puzzle Training keeps its progress on this PC even when local history is
  off (repetition needs it); delete it in Settings → Profiles & privacy. It
  trains one local player, and does not use Stockfish or your game analysis
  (yet).
- Threefold repetition and the 50-move rule are not announced on the board,
  though the engine scores repetitions as draws.

## Licenses

- Ply's own code: MIT (`LICENSE`).
- Stockfish 19: GPL-3.0 (binary, license and source are in the `stockfish`
  folder of every install). Cburnett pieces: GPL-2.0-or-later. dartchess:
  GPL-3.0. Because these are bundled, the distributed app as a whole is under
  the GPL-3.0; this repository plus the referenced upstream sources is its
  complete source.
- Opening names: CC0 (Lichess chess-openings).

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for versions, sources,
checksums and attribution, and [CHANGELOG.md](CHANGELOG.md) for what changed.
