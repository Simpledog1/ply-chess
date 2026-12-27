# Lucas Chess vs Ply: training research, taxonomy and roadmap

Research date: 2026-12-19. Nothing in the Ply code was changed to produce this document.

## 0. How to read this document

Every claim carries one of three labels:

- **[V]** Verified in this session by reading Ply's source (`C:\ply chess`) or Lucas Chess R6's source
  (`github.com/lukasmonk/lucaschessR6`, `main` branch, shallow clone, read-only, files under `bin/Code/` and
  `Resources/`). The file is named so you can check it.
- **[R]** My recommendation or design opinion. Not a fact about either program.
- **[B]** Background knowledge about chess or learning science that I did **not** verify here. Treat as a lead, not evidence.

### What I could not verify (read this first)

1. **Lucas Chess's official manual.** The English "Train" guide PDF
   (`lucaschess.pythonanywhere.com/static/pdf/english/Lucas Chess 2-Train.pdf`, dated 2022) has an unreadable text layer, and the
   Hungarian/German guides were not read. So what each training mode *does* comes from **source code and bundled
   data**, not from the documentation's wording. The home page lists the mode names only.
2. **The original Woodpecker book** (Smith & Tikkanen). I read two ChessBase articles about it
   (2018 and 2022). Both Lichess blog posts I wanted (critiques, SRS hybrids) returned HTTP 403. So the "original
   method" section is thin and anything about Seven Circles, cycle schedules or research critiques is **[B]**.
3. **Lucas Chess modules I only skimmed:** Washing Machine, Transsiberian Railway, Everest expeditions, Learn a
   Game, Memory, Play like a Grandmaster, Calculating power. I know their menu names and file layout, not their
   scoring details.
4. **Licences of Lucas Chess's bundled puzzle data.** The program is GPL-3.0 (repo `LICENSE`), but the position sets come
   from named third parties (UNED chess school, Uwe Auerswald, Bill Harvey, Eduardo Sadier, Rui Grafino...). I
   found no per-set licence. **Do not copy any of that content into Ply** without checking each author's terms.
5. I did not run Lucas Chess. The behaviour below is my reading of its code.

---

## 1. Executive summary

1. **Ply is further along than a puzzle app.** It already has an adaptive, rating-calibrated Woodpecker system (3 cycles,
   collections of 50/100/200/custom, weak-theme targeting, explainable rules), a spaced-repetition queue for the player's
   own blunders, habit drills with Stockfish grading, 103 endgame drills against Stockfish, an opening trainer built from the
   player's own games, and a refutation demo that shows *why* a wrong move fails. Lucas Chess has none of the adaptive
   rating logic and nothing like the refutation demo. [V]
2. **What Lucas Chess's "Learn tactics by repetition" really is.** It is *not* the Woodpecker method. It is a
   within-session repetition engine: each puzzle is shown five times in one block at growing gaps (default 3, 5, 9, 17 other
   puzzles in between), the whole block is repeated in a second pass, mistakes push you *backwards* in the queue, and after
   ten distinct misses a "reinforcement" mode drills only the missed ones until two clean passes. [V `Tactics/Tactics.py`]
   That is closer to massed practice with expanding intervals inside one sitting. The Woodpecker idea (same set, days apart,
   each pass faster) is a different, longer-horizon design.
3. **Lucas Chess's real strengths are breadth and content.** About 390,000 bundled training positions, 7 mate depths, single-move
   ("only move") sets, a daily engine-graded test, timed-vision drills ("Turn on the lights"), and a Leitner-box
   trainer. [V] Its weaknesses are exactly where Ply should aim: **no teaching** (I found no lesson/curriculum module in
   `bin/Code`), manual difficulty choice, almost no per-puzzle statistics, and no link between a missed pattern and an
   explanation. [V for structure; the "no teaching" conclusion is from the module list, not the manual]
4. **Ply's biggest gap is the one you named: teach before testing.** The Library is 8 hand-written lessons, each with
   2-3 short paragraphs and 4 practice positions chosen by popularity from the bundled pack. Progress is a bare set of solved
   puzzle ids in `settings.json`. There is no prerequisite order, no mastery check, and no button that turns a lesson into a
   Woodpecker set. [V `lib/library/lessons.dart`, `lib/ui/library/`, `lib/storage/settings.dart`]
5. **The cheapest big win is already half-built.** `CustomCriteria` (themes + rating range + size) and `criteriaForWeakness`
   already turn "a theme at my level" into a collection. A lesson only needs to hand its theme and stage to that function. [V]
6. **Lichess's puzzle database cannot carry your whole taxonomy.** It has 75 visible theme keys, all tactical, mating or
   phase tags. It has **no** tags for overloading (folded into `deflection`), Legal's mate, ladder mate, Greek gift,
   perpetual check, stalemate tricks, fortresses, any positional idea, or endgame *technique* (opposition,
   Lucena...). [V, full list fetched from `lila/.../PuzzleTheme.scala`] So the taxonomy needs a second layer that Ply owns.
7. **Recommended shape:** keep JSON and Dart, add one *Curriculum* (static data) and one *Learning progress* store, and
   converge all puzzle-like activity on the existing `Attempt` record so a single stats engine can feed Woodpecker,
   lessons, Insights and recommendations. No new dependency is needed for the first two roadmap tiers.
8. **A few small defects in Ply's training data layer** are worth fixing before building on it (section 2.6). [V]

---

## 2. What Ply has today (audit)

### 2.1 Stack and storage [V]

- Flutter/Dart app, `dartchess 0.14.0` for rules, Stockfish bundled and run over UCI, `flutter_soloud` for audio. Only 4 runtime
  dependencies besides Flutter (`pubspec.yaml`).
- **No database.** Everything is JSON in the data folder, written to a temp file then renamed (atomic); unreadable files are
  renamed `*.corrupt-<time>` rather than overwritten (`lib/training/training_store.dart`, `endgame_progress.dart`).
  Files: `settings.json`, `ply_data.json`, `puzzles.json`, `training.json`, `blunders.json`, `endgames.json`, `board_drills.json`.
- Windows desktop is the shipped target. `docs/DEVELOPMENT.md` documents an Android arm64 build with a single-column layout, but
  the README says a phone version is "not ready to use". Several screens already switch layout at 860 px
  (`_ReaderLayout` in `library_screen.dart`).
- Offline-first: starter pack ships in the bundle; only game download and extra puzzle download need the network.

### 2.2 Puzzle data [V]

- `assets/puzzles/lichess_starter.csv`: **7,938 puzzles**, Lichess database format, ratings 600-2799 (deciles 878, 1088, 1298, 1515,
  1724, 1934, 2153, 2359, 2582), solution length 1 move: 875, 2 moves: 3,395, 3 moves: 2,514, 4 moves: 909, 5 moves: 245.
  Built by `tool/build_puzzle_pack.js`: 22 rating bands x up to 370 puzzles, at most 45 per primary theme per band, filtered for
  rating deviation, popularity and play count.
- Lichess data is CC0 (`database.lichess.org`, quoted in `docs/TRAINING.md` and re-read this session).
- Theme counts in the pack (a puzzle carries several): fork 533, pin 430, skewer 306, discoveredAttack 357, discoveredCheck 324,
  doubleCheck 301, deflection 307, attraction 267, hangingPiece 270, trappedPiece 199, xRayAttack 187, clearance 183, interference 164,
  capturingDefender 159, intermezzo 216, zugzwang 213, quietMove 483, defensiveMove 303, sacrifice 1,123, backRankMate 144,
  smotheredMate 95, anastasiaMate 109, arabianMate 123, bodenMate 91, operaMate 172, pillsburysMate 196, morphysMate 124,
  promotion 77, enPassant 128, castling 104, **underPromotion 1**, rookEndgame 365, pawnEndgame 252, bishopEndgame 177,
  knightEndgame 183, queenEndgame 210. `equality` appears **0** times.
- Consequence: a per-motif ladder across ten rating bands has only a few dozen puzzles per band for common motifs and almost
  nothing for rare ones. Rare themes would need the in-app download (`/api/puzzle/batch/{angle}`) or a theme-first rebuild of the pack.

### 2.3 Woodpecker implementation [V `docs/TRAINING.md`, `recommender.dart`, `training_store.dart`, `training_stats.dart`]

| Aspect | Ply today |
|---|---|
| Set size | 50 / 100 / 200 recommended, or custom 10-1000 |
| Cycles | Always 3, same membership, fresh seeded order each cycle (difficulty thirds interleaved, neighbours with same primary theme swapped apart) |
| Selection | Centred at `estimate - 100` rating, +/-150 widened to +/-450; about 30% from weak themes, rest general, no main theme above about 12% |
| Level | 12-puzzle adaptive calibration, Elo-style estimate with deviation; only first exposures (calibration and cycle 1) move it |
| Wrong move | Retry (default) or Reveal; refutation demo shows why it fails |
| Hints | 3 levels: theme, piece, move; any hint or wrong move removes first-try credit |
| Tracking | Per attempt: elapsed ms, solved, first-try, wrong moves, hint level, skipped, moves tried |
| Stats | First-try and eventual accuracy, median time, per-theme stats, "repeated success" |
| Mastery | Last two attempts first-try within 60 s ("provisional") |
| Next collection | Difficulty +75 / 0 / -100 from cycle-1 accuracy and median time; used puzzles excluded unless reuse allowed |
| Storage | Each collection keeps a copy of all its puzzles; the whole `training.json` is rewritten on every attempt (`_write`) |

What is **not** there:

- No per-cycle time target. The original method asks for each pass to be faster; Ply measures time but never asks for it.
- No re-queue of misses inside a cycle or between cycles. A puzzle missed in cycle 2 is just missed; it does not return before cycle 3.
- No retention check after a collection completes. "Mastered" is a dashboard count, never scheduled again.
- No requirement to play out the whole line mentally first; the player is checked move by move.
- `TrainingInsightsSource` exists but "Insights itself does not use it yet" (the doc says so).

### 2.4 Other training systems in Ply [V]

- **Your blunders** (`blunder_store.dart`): a real spaced-repetition queue. Box counter with intervals `[1, 3, 7, 21, 60]` days; a
  first-try solve pushes the position out, any failure resets it to box 0 and due now. Also holds failed habit-drill positions.
- **Habit drills** (`habit_drill.dart`, `remediation.dart`): positions from the player's own reviewed games; passes if Stockfish's
  choice or within 3 win-% points and not the habit; "Think first" 5 s lock for rushed positions.
- **Quick fix**: 12 puzzles for a habit, outside the collection and rating.
- **Endgame drills** (`endgame_catalog.dart`, `endgame_progress.dart`): 6 groups, 29 subcategories, 103 `EndgameDrill` entries
  (two rooks, queen, rook, two bishops, bishop+knight mates; winning/drawn K+P, intermediate and advanced; rook endings;
  bishop/knight/queen endings; imbalances), played against Stockfish, Stockfish-verified in tests. Progress is binary: solved / clean.
- **Opening trainer** (`opening_drill.dart`): finds where the player leaves book in their own games; "Fix" repeats the stronger move.
- **Board drills** (`coordinates.dart`): find / name / colour / read-the-move.
- **Insights** (`analysis/insights.dart`, `habits.dart`): 13 habits, evidence thresholds, "Train this" opens a custom collection.
- **Game analysis** (`analysis/review.dart`, `lessons.dart`): per-move classification and 11 `LessonKind` learning points (missed mate, back-rank
  weakness, hanging piece, missed fork, ...), tied to concrete positions.

### 2.5 The Library [V]

- `libraryLessons` has 8 entries: loose pieces, fork, pin, skewer, discovered attack, back-rank mate, deflection, mate in two. Each is
  2-3 `(heading, text)` pairs of 1-3 sentences.
- Practice positions are not authored. `libraryExamples` picks the 4 most popular bundled puzzles of the lesson's Lichess theme in a
  rating window with at most 3 player moves, no repeats across lessons.
- UI (`lesson_reader.dart`): board on the left, text and a "Your turn" panel on the right; wrong-move demo, Show solution, Next position.
- Progress: `settings.libraryDone` (a `Set<String>` of puzzle ids). A lesson card shows "x of 4 solved". No gating, no prerequisite, no mastery
  assessment, no "practise this in Woodpecker", no link back from a failed Woodpecker puzzle to its lesson.
- Studies: user-opened annotated PGN, main line only, no variations (`study.dart`).

### 2.6 Defects and inconsistencies found while tracing [V]

1. `weakness_themes.dart` maps "Defence" to `{'defensiveMove', 'escape', 'trappedPiece'}`. **`escape` is not a Lichess theme** (not in the 75 keys),
   so it matches nothing. Harmless but dead.
2. `discoveredCheck` (324 puzzles in the pack) is missing from `_motifPriority` and `_themeNames` in `puzzle.dart`, so it is named by a
   split-at-capitals fallback and can never be a puzzle's primary theme unless nothing else matches.
3. The pack builder picks a puzzle's motif as the *first listed* non-excluded theme (`themes.find(...)`), while the app's `primaryThemeOf`
   uses a priority list. The two can disagree, so per-theme quotas in the pack do not equal per-theme balance in a collection.
4. Lesson progress lives in `settings.json` as bare ids. Expanding the Library on that representation will make settings grow and
   cannot express "mastered" or "last practised".
5. `TrainingStore._write` serialises the full state, including a copy of every puzzle and every attempt's move list, after each attempt. Fine at a
   few hundred puzzles; it will not scale to years of history.
6. `equality` puzzles are absent from the pack, so "find the only saving move" content is thin (303 `defensiveMove` only).

---

## 3. Lucas Chess, analysed

### 3.1 What it is [V]

Python 3.12 + PySide6 desktop GUI, GPL-3.0 (`readme.md`, `LICENSE`), engines over UCI, SQLite-style `DictSQL` stores for progress. Its **Train** menu
(`bin/Code/Menus/TrainMenu.py`) is the whole information architecture for learning:

| Group | Entries |
|---|---|
| Basics | Check your memory on a chessboard; Find all moves (player/opponent); Becoming a knight tamer; Moves between two positions (10 levels); The board at a glance; Coordinates (basic / by blocks / visualise and write); Writing down moves of a game |
| Tactics | Training positions; Learn tactics by repetition; **Tactics with the Leitner method**; Find best move; Your daily test; Determine your calculating power; Turn on the lights (memory mode, calculation mode, one line) |
| Games | Play like a Grandmaster; Captures and threats in a game; Count moves; Unscramble the moves; Resistance test (normal, blindfold, hide own pieces, hide opponent pieces); Learn a game (memorise / play against) |
| Openings | Train the opening lines of a book; Training with a book |
| Endings | Training mates (mate in 1-7); Mate in 1½; Endings with Gaviota tablebases |
| Long-term | Training on a map; Transsiberian Railway; Expeditions to the Everest; The Washing Machine |
| Elsewhere | "Singular moves" ("Calculate your strength", "Challenge 101"), competitions with tutor, Elo-rating, leagues, databases, polyglot book factory, engine tournaments |

There is **no menu entry that explains a concept**. Training is "positions plus a label". [V from menu and module list]

### 3.2 Bundled content [V `Resources/Trainings`, counted by script]

| Set | Positions | Notes |
|---|---|---|
| Checkmates by Eduardo Sadier | 356,080 | 180,805 mate-in-2 and 175,275 derived mate-in-1 |
| Checkmates in GM games | 13,939 | Mate in 1 (2,636) to Mate in 9 (25) |
| Singular moves to win | 7,740 | Levels 1-5 |
| Singular moves to equalize | 792 | Levels 1-5 |
| Pawn endings | 4,317 | KPK to KPPPPKPPP |
| Tactics by Uwe Auerswald | 3,518 | Decoy 419, Deflection 772, Different themes 475, Drawing combinations 113, Interference 119, Pawn promotion 243, Pin 182, Removal of defence 875, Removal 320; 5 difficulty tiers per theme |
| Checkmates and Puzzles by Bill Harvey | 2,174 | Mate in 2/3/4 and "Puzzle Rush" 1,002 |
| Tactics by UNED chess school | 540 | 9 themes x 60: annihilation of defence, attacking defender, decoy, discovered attack, double attack, interception-blockade, pawn promotion, pin, x-ray |
| Checkmates from FICS | 813 | |
| Endgames (Rui Grafino, Victor Perez), Technique (Tumbarello) | not counted | different line format; Grafino has 22 files incl. Lucena, Philidor, Reti, Saavedra, Vancura, the four basic mates |

Total counted: about 390,000. Position format (`.fns`): `FEN | label (source, difficulty, comment) | solution as PGN with variations | optional game context`.
The variations in the solution are **accepted alternatives** (`ManagerTactics.player_has_moved_dispatcher`).

So Lucas Chess's theme coverage in tactics is **narrow**: about 9-10 named motifs (UNED, Uwe), with the rest being mates, endings and "single move" sets.

### 3.3 Other modes, as the code shows them [V unless stated]

- **Leitner** (`Leitner/Leitner.py`). 4 boxes plus a "win" box. Session of 30 items (minimum 10). A new item that is solved enters box 2; each success moves it
  up one box; any miss sends it to box 1 (a "won" item that fails goes to the last box). Box *b* is due when `last_session + b <= current session`, so spacing is in **sessions, not calendar
  days**. Box quotas per session come from an exponential distribution (`distribute_exponentially(4, 7, 1.0)`). The set is finished when every item is in the win box.
- **Daily test** (`ZQT/WindowDailyTest.py`). Default 5 random positions (from bundled master-game data or your own FEN/PGN file), engine analyses each for 7 s by default; result is
  **average centipawns lost** and **average seconds**, stored per date. A long-term trend, not a puzzle score.
- **Turn on the lights** (`TurnOnLights/TurnOnLights.py`). Timed blocks of lines from the UNED and Uwe sets, memory mode or calculation mode. Seconds map to a title (under 0.7 s per
  move "Mind-bending", under 1.0 "Grandmaster", ... 5.5 "Beginner"). Penalties: 5 s per error and 10 s per help in normal mode; 8+2n and 10+5n in "think" mode. Best time per block is kept.
- **Singular moves** (`SingularMoves/SingularMoves.py`). Blocks of 10 positions drawn by difficulty (3 level-1, 3 level-2, 2 level-3, 1 level-4, 1 level-5), deliberately ordered easy to hard,
  stored and repeatable. These are "only move" positions: very close to Ply's idea of finding the *only* saving or winning move.
- **Find best move (BMT)** (`BestMoveTraining/BMT.py`). Positions with engine multi-PV candidate lists and a points budget; each position ends in a 0-8 state from `points / max_points`.
  `AnalysisGameSaveTrainings.py` writes BMT sets and "brilliancies" files from the **player's own analysed games**, so Lucas Chess does have "training from your mistakes", but as a set you build and
  run manually.
- **Resistance test** (`Resistance/Resistance.py`): how many moves you survive against an engine at a configured time/points limit, with blindfold and piece-hiding variants.
- **Play like a GM**, **Captures and threats** (`ForcingMoves/ForcingMoves.py` classifies every check, capture and threat for a position), **Count moves**, **Unscramble**, **Learn a game**, **Washing Machine**,
  **Everest**, **Transsiberian**: names and file layout seen; scoring not read. [unverified]

### 3.4 What it gets right (worth borrowing) [R, based on V above]

- **Content as plain files.** A training is a text file plus a small `Config.ini`; users add their own. That is why it has so much material.
- **Forcing the full line.** "Advanced mode" hides coordinates and asks the player to solve the whole line (`ManagerTactics.advanced_return`), with errors and helps counted as penalties.
- **Accepted alternatives** are part of the data (PGN variations), and the right alternative is shown as arrows rather than called wrong.
- **Expanding gaps inside a session.** Cheap and effective for first learning.
- **Speed as an explicit score** (Turn on the lights titles, daily test seconds).
- **"Only move" sets** as their own category, separate from "mate in N".
- **Visualisation/blindfold family** (knight tamer, board at a glance, moves between positions, blindfold resistance).

### 3.5 What it gets wrong or leaves undone [R, based on V]

- No explanation layer, no prerequisite order, no concept map.
- Difficulty is chosen by the player from a menu; there is no rating model, so a set is too easy or too hard until the user guesses right.
- Per-puzzle results are not kept; a run stores total seconds and total errors, plus the reinforcement list (`Tactics.py: end_training`, `genera`). You cannot ask "which themes am I weak at?"
- A **hint counts as an error** and can roll you back; a wrong move gets a beep and no explanation (`ManagerTactics.help`, `put_penalization`).
- Spacing is by sessions or positions, not calendar time; there is no forgetting model across days.
- Desktop-only, dated Qt interface (my impression of the framework, not verified by running it).
- Sets are positions with a one-line label; the "theme" is the file name, so one position has one theme.

---

## 4. Deep dive: the Woodpecker method and Lucas Chess's version

### 4.1 The original method (what I could verify)

From the ChessBase articles (2022: `en.chessbase.com/post/the-woodpecker-method-how-to-get-the-best-of-both-worlds`; 2018: `.../playchess-fritz16-chessbase-woodpecker-method-2018`):

- A set of roughly **1,000** positions of moderate difficulty ("neither too hard nor too easy"), solved completely, then **again in half the time or as fast as you can**,
  repeated. A stamina goal of the whole set in 24 hours is mentioned; Smith "just barely" did it in under 23 hours.
- The solution must be worked through **meticulously in the mind** on every pass, whether or not you remember it, "and even alternatives you may have calculated from before".
- Book solutions can be wrong or incomplete (a `Qa8+` example allowed a perpetual); alternatives should be checked, ideally with an engine.
- The 2018 article suggests building the set from the **player's own (blitz) games** because those are easier to remember. Both articles stress it is "serious work and not some magic bullet".

[B] Smith's book is commonly described as seven cycles on a shrinking schedule (about 4 weeks, 2 weeks, 1 week, ...), ~1,100 positions from World Champions' games. I did not verify these numbers.

### 4.2 Separating the method from the implementations

| Element | Original Woodpecker | Lucas Chess `Tactics` | Ply today |
|---|---|---|---|
| Unit of work | One fixed set of ~1,000 | A block of `PUZZLES=100` drawn from files by weight | Collection of 50-200 (custom 10-1000) |
| Repetition horizon | Days to weeks between passes | Inside one session: 5 exposures per puzzle at gaps 3, 5, 9, 17; then block repeated (`REPEAT`) | 3 passes; no time rule |
| Speed | Each pass faster (halving) | Not scored per puzzle; total seconds only | Measured, not required |
| Error handling | Re-solve; check alternatives | Roll back 1-4 positions by quartile; after 10 distinct misses, reinforcement until 2 clean passes | Retry or Reveal; no re-queue |
| Difficulty | Chosen once | Chosen from menu (Uwe: Beginner...Grandmaster weights of 5 files) | Adaptive by rating estimate |
| Whole-line calculation | Required | Optional "advanced mode" | Not required |
| Source of positions | Books / own games | Fixed bundled files | Lichess pack; own blunders handled separately |

### 4.3 Lucas Chess's mechanism in detail [V `Tactics/Tactics.py`, `ManagerTactics.py`, `Resources/Tactics/*/Config.ini`]

Defaults in code (a `Config.ini` can override per training):

- `PUZZLES=100`, `JUMPS=3,5,9,17`, `REPEAT=0,1`, `PENALIZATION=1,2,3,4`, `SHOWTEXT=1`, `REINFORCEMENT_ERRORS=10`, `REINFORCEMENT_CYCLES=2`.
- **Order generation (`Tactic.genera`).** Puzzles are placed one after another into a queue; after placing puzzle *x*, copies are inserted after 3, 5, 9 and 17 free slots. So each puzzle appears
  **5 times per block** with expanding gaps (my reading of `busca`, and the docstring "3 = entrenam1, otro, otro, otro, entrenam1" agrees). `REPEAT` then builds blocks: 0 = original order,
  1 = reshuffled, 2 = copy of previous. Default `0,1` = two blocks. A 100-puzzle training is therefore about **1,000 plays**.
- **Penalty (`penalization_positions`).** The block is split into `len(PENALIZATION)` equal parts; an error in the first part moves the next position back 1, in the last part back 4. Later errors cost more.
- **Hints.** First `help()` marks the from-square, second shows an arrow; **each call is a penalty** (`put_penalization`). After 3 wrong tries the piece is marked, after 6 the arrow shows.
- **Reinforcement.** Distinct positions with errors are collected. At 10, they are shuffled and repeated `REINFORCEMENT_CYCLES` times; an error in that mode restarts it; it only ends after clean passes.
- **Advanced mode.** Coordinates hidden, the whole line to be entered in `WindowSolve`; errors/helps still penalise; failure drops back to normal play.
- **Records.** Per run: start/end date, seconds spent thinking, error count, reference text and the settings used (`HISTO`). Not per puzzle.
- **Content difficulty** is by file: UNED sets use `ALL` or per-theme files; Uwe Auerswald offers six categories (Beginner...Grandmaster) as weighted mixes of five difficulty files (e.g. Amateur = 70% D1 + 30% D2).

### 4.4 What Ply should adopt, improve, or avoid [R]

**Adopt (adapted):**

1. **Expanding gaps in cycle 1 only.** Lucas Chess's best idea. For a first pass, show a missed puzzle again after 3-5 others, then 9 more, instead of waiting for cycle 2. It helps a
   learner who has never seen the pattern, and it does not distort the Woodpecker part (cycles 2-3 stay clean).
2. **Reinforcement of leeches.** After a cycle, puzzles missed in two cycles go to a short "leech" list that must be solved first-try twice before the cycle count continues.
3. **Whole-line mode.** A "Calculate first" option: the player types or clicks the full line before any reply is played, then sees it verified. This directly attacks the memorisation risk.
4. **Accepted alternatives.** Ply already accepts any mate; extend to engine-verified alternatives (equal outcome within a tolerance), as Habit drills already do.

**Improve:**

5. **Time targets per cycle** with the original's logic: cycle 2 target = median of cycle 1 x 0.6, cycle 3 = x 0.4, shown as a bar, never as a failure. Ply already has the data.
6. **Retention schedule after completion.** Reuse the blunder queue's boxes (`[1, 3, 7, 21, 60]` days) for each "mastered" puzzle. This replaces the original's never-ending repetition with something
   that costs 2 minutes a day.
7. **Hint cost, not hint punishment.** Keep Ply's "no first-try credit" rule, and **do not** adopt Lucas Chess's rollback-on-hint; it teaches players to avoid hints.

**Avoid:**

8. **Positions rolled back for errors** as the main teaching device (rewards guessing speed over understanding).
9. **Grouping by file/theme only.** One position can carry several motifs; Ply's multi-tag model is better.
10. **A fixed ~1,000-position set.** For a developing club player it is the wrong size; Ply's 50-200 with calibration is fine, and bigger sets should be a *chain* of collections.

### 4.5 Designing against memorising answers [R]

The risk: by cycle 3 the player recalls "Nf7" and plays it with no calculation. Remedies, from cheapest:

| Idea | Mechanism | Cost |
|---|---|---|
| Recognition prompt | In cycles 2-3, before moving, pick the theme from 4 choices (Lichess tags give wrong options for free). Answer is scored and timed separately | Low |
| Calculate first | Whole line entered before the reply plays (section 4.4.3) | Medium |
| Flipped presentation | Board orientation flipped or mirrored left-right in later cycles. Only valid when there are no castling rights and (rarely) no en-passant right; detect and skip otherwise | Low-Medium |
| Transfer swap | In cycle 3, replace 20-30% of puzzles by unseen puzzles with the **same primary theme and similar rating**; report accuracy on those separately ("did the pattern transfer, or only the answer?") | Medium |
| Same-looking, different answer | Occasionally insert a puzzle with a near-identical position but a different solution (needs data; skip at first) | High |
| Recognition drill | A separate "Flash" mode: 3 seconds to name the theme or move, no solving | Medium |

The **transfer swap** is the most valuable because it turns the question "is this working?" into a number Ply can show.

---

## 5. Tactical puzzle taxonomy for Ply

### 5.1 Tag model [R]

A tag has a **kind**, because "pin", "back-rank mate" and "Lucena position" are different sorts of thing and must not compete as one list:

| Kind | Meaning | Examples |
|---|---|---|
| `motif` | A tactical mechanism | fork, pin, deflection |
| `mate_pattern` | A named final position | back-rank, smothered, Boden |
| `theme_goal` | What the puzzle achieves | equality, advantage, crushing, mate |
| `calc` | Calculation skill demanded | quiet move, long line, only move |
| `defence` | Defensive idea | perpetual, stalemate trick, fortress |
| `position` | Positional or strategic idea | outpost, pawn break, prophylaxis |
| `endgame_tech` | Endgame technique | opposition, Lucena, triangulation |
| `endgame_mat` | Material type | rookEndgame, bishopEndgame |
| `phase`, `length`, `origin` | Metadata | opening, short, master |

A puzzle has a **set** of tags with a `source` (`lichess`, `ply-curated`, `ply-detected`) and an optional `confidence`. A **primary tag** is derived (not stored): the highest-priority motif or
mate pattern, as `primaryThemeOf` already does. Lichess tags are "automatically tagged" and refined by votes (database page, quoted), so they are noisy; Ply-curated tags win on conflict.

Lichess already provides these keys (75 visible, [V]): the `motifs`, `advanced`, `mates`, `mateThemes`, `specialMoves`, `phases` groups listed in section 5.3. Ply's own layer is needed for everything marked "no Lichess tag" below.

### 5.2 Which kinds belong in Woodpecker

| Training type | Woodpecker (repeat until automatic)? | Better form |
|---|---|---|
| Motif and mating-pattern puzzles | Yes | Core use |
| Combinations, multi-motif | Yes, at higher rating | |
| Defensive "only move" | Yes, after motifs | |
| Positional exercises | **No** | Stockfish-graded multi-answer drill like Habit drill; several moves are fine |
| Endgame technique | **No** (not as puzzles) | Play-out vs Stockfish (existing) plus a short "named positions" recall set |
| Calculation / visualisation | **No** | Its own timed drills; scored on depth and accuracy |

### 5.3 A. Basic tactical motifs

| Concept | Subtypes to teach | What to recognise | Exercise type | Relations | Level | Place | Lichess tag |
|---|---|---|---|---|---|---|---|
| Hanging piece | undefended; insufficiently defended; counting attackers vs defenders | A piece with fewer defenders than attackers | "Which piece is loose?" tap, then capture | Foundation for all | Beginner | Library, then Woodpecker | `hangingPiece` |
| Fork | knight, queen, pawn, king fork, royal fork | One piece, two valuable targets | Find fork square | Double attack; often follows a check | Beginner | Both | `fork` |
| Double attack | piece + discovered, two threats of different kinds | Two simultaneous threats, not necessarily one piece | Find the move making two threats | Parent of fork, discovered attack | Beginner | Library | none (folded into fork/discovered) |
| Pin | absolute, relative, pin against queen/king/back piece; cross-pin | Slider, target, more valuable behind | Win the pinned piece | Skewer is the reverse; x-ray | Beginner | Both | `pin` |
| Skewer | king skewer, queen skewer | Valuable piece in front | Find the line | Pin | Beginner-Interm. | Both | `skewer` |
| Discovered attack | with check, with capture, with threat | Blocker moves with tempo | Which piece to move | Double check, discovered check | Intermediate | Both | `discoveredAttack`, `discoveredCheck` |
| Double check | classic, with mate | Two checking pieces at once | Find only legal reply (king move) | Discovered check | Intermediate | Both | `doubleCheck` |
| Deflection | of defender, of guard of mate square | One piece holds the position; make it leave | "Name the piece doing the job, then force it away" | Overloading, decoy | Intermediate | Both | `deflection` (Lichess says "also called overloading") |
| Decoy / attraction | king to a square; piece to a square | Sacrifice that forces a piece onto a bad square | Find the sacrifice | Deflection (opposite direction) | Intermediate | Both | `attraction` |
| Clearance | square, line, diagonal | Own piece in the way of a better plan | Vacate with tempo | Discovered, interference | Intermediate | Both | `clearance` |
| Interference | on a line; of a defence | Piece lands between two enemy pieces | Block the connection | Deflection family | Intermediate-Adv. | Both | `interference` |
| Overloading | one defender, two duties | Count duties, not attackers | Attack the second duty | Deflection | Intermediate | Library; Woodpecker via `deflection` | **no separate tag** |
| Removing the defender | capture, exchange, chase | Defender is the only guard | Capture the guard | Deflection | Beginner-Interm. | Both | `capturingDefender` |
| Trapping a piece | bishop trap, rook trap, queen trap | Piece with few safe squares | Attack it so no square works | Hanging piece | Intermediate | Both | `trappedPiece` |
| Zwischenzug | intermediate check, intermediate capture, intermediate threat | Expected recapture is not forced | Insert the stronger move first | Quiet move, combinations | Intermediate-Adv. | Both | `intermezzo` |
| X-ray | attack through; defence through | A line passes through a piece | Use the hidden piece | Pin, skewer, discovered | Intermediate-Adv. | Both | `xRayAttack` |
| Back-rank weakness | exploit; defend by luft | Boxed-in king, one rook check | Count defenders of entry | Mate pattern, deflection | Beginner | Both | `backRankMate` (mate only) |
| Collinear/other Lichess motifs | collinear move, exposed king, advanced pawn, attacking f2/f7 | | | | | Library as a "short" | `collinearMove`, `exposedKing`, `advancedPawn`, `attackingF2F7` |

### 5.4 B. Checkmating patterns

Lichess has the largest tag coverage here (18 mate-pattern keys plus `mate` and `mateIn1..5`). [V]

| Pattern | Core idea | Lichess tag | Level |
|---|---|---|---|
| Back-rank | Rook/queen on the back rank vs a king hemmed in by its own pawns | `backRankMate` | Beginner |
| Smothered | Knight check, king boxed in by its own pieces | `smotheredMate` | Beginner-Interm. |
| Anastasia's | Knight + rook along edge file | `anastasiaMate` | Intermediate |
| Arabian | Knight + rook in the corner | `arabianMate` | Intermediate |
| Boden's / double-bishop | Two bishops on crossing or adjacent diagonals | `bodenMate`, `doubleBishopMate` | Intermediate |
| Opera | Rook check backed by a bishop (Morphy's opera game) | `operaMate` | Intermediate |
| Morphy's / Pillsbury's | Bishop + rook on a hemmed king | `morphysMate`, `pillsburysMate` | Intermediate |
| Dovetail, swallow's tail, triangle, hook, corner, kill box, epaulette, Vukovic, Balestra, blind swine | Further named patterns | one key each | Adv. |
| Mate in N | Calculation depth, not a pattern | `mateIn1`..`mateIn5` | Beginner to Adv. |
| **No Lichess tag** | Legal's mate (opening trap with a queen sacrifice), ladder/rolling rooks, Greek gift (`Bxh7+` plan, a *combination* more than a mate), queen+rook battery patterns, bishop+knight corner mate technique | Ply layer, curated lessons | |

Note: `attackingF2F7` is the f-pawn attack, not the Greek gift. Greek gift should be a *combination* lesson.

### 5.5 C. Combinations

| Concept | Subtypes | Recognise | Exercise | Lichess | Level |
|---|---|---|---|---|---|
| Sacrifice | decoy sac, clearance sac, demolition of pawn cover, Greek gift, Nxf7 / Bxh7 | Material given for a forced gain | "Is the sacrifice sound? find the follow-up" | `sacrifice` | Intermediate |
| Exchange sacrifice | Rook for minor piece; positional exchange sac | Piece activity beats material count | Judged by Stockfish, multiple answers | none | Adv. (positional exercise) |
| Queen sacrifice | | Queen for mate or decisive material | | `sacrifice` | Adv. |
| Quiet move | Prophylactic, preparatory, "Blow of the quiet move" | No check, capture or immediate threat, but unstoppable | Find the move with no forcing features | `quietMove` | Intermediate-Adv. |
| Multi-motif combination | Clearance then fork; deflection then mate | Chain of two or more motifs | Name each link | multiple tags | Adv. |
| Counterattack | Reply to a threat with a bigger threat | | | `defensiveMove` partly | Adv. |

### 5.6 D. Defensive tactics

| Concept | Recognise | Lichess | Notes |
|---|---|---|---|
| Only saving move | Everything else loses | `defensiveMove`, `equality` | `equality` absent from the pack; download it |
| Defensive sacrifice | | partial | |
| Perpetual check | Repeating checks | **none** | Needs own curated set; the king cannot hide |
| Stalemate trick | Sacrifice to leave the king without a move | **none** | Curated; also a *defender's* resource |
| Fortress | Material up, cannot progress | **none** | Endgame family; not a Woodpecker puzzle |
| Escaping a mating net | | partial | Mirror image of mate patterns |
| Neutralising threats | Prophylaxis against a plan | **none** | Positional exercise form |

### 5.7 E. Positional and strategic exercises [R]

Lichess has **no** such tags. These are not puzzles with one answer; they are *judgement* tasks, best graded as Habit drills are (Stockfish's choice or within a tolerance, plus a reason shown).

| Concept | Exercise form |
|---|---|
| Improve the worst piece | "Which piece is worst?" then "where should it go?" |
| Outposts, weak squares | Tap the outpost; tap a square the opponent cannot challenge |
| Pawn breaks | Pick the break; Stockfish grades |
| Pawn structure (isolated, doubled, backward, passed, hanging pawns) | Name the weakness, choose the plan |
| Good vs bad bishop | |
| Prophylaxis, restriction, space | "What does the opponent want?" (Ply's engine already computes the threat for the T key) |
| King safety | Existing Insights habits already detect several; connect |
| Strategic exchanges | When to trade which piece |

Source: positions drawn from the player's own games (the existing review data) and from curated PGN studies, graded with Stockfish. Do not seed from the Lichess puzzle database.

### 5.8 F. Endgames

Ply already covers many as *play-out drills*. [V `endgame_catalog.dart`] What it lacks is **naming and concept recall** (the lesson), plus puzzles that test the idea without a 40-move playout.

| Concept | Ply today | Missing |
|---|---|---|
| Opposition, triangulation, rule of the square, key squares | partly inside "Winning/Drawn King and Pawn" drills | lesson + short "find the move" set |
| Lucena, Philidor, Vancura, Saavedra | rook endings group has drills | named-position recall ("what is this position and what is the plan?") |
| Zugzwang | `zugzwang` puzzles in pack (213) | lesson |
| Promotion races, underpromotion | `promotion`, `advancedPawn`; `underPromotion` has **1** puzzle in the pack | download more |
| Fortress, drawing techniques | "Drawn ..." drills | lesson |
| Minor-piece endings | bishop, knight, knight vs bishop drills | lesson |

Keep drills as play-outs. Add a lesson layer and a small "technique puzzle" set authored from the endgame catalog itself (each drill already has a `hint`, goal and par).

### 5.9 G. Calculation and visualisation

None of this is a Woodpecker puzzle. It is a separate family. Ply has the foundation (Board drills: coordinates). Lucas Chess has the closest models: Find all moves, Moves between two positions, Board at a glance, Check your memory on a board, Resistance blindfold variants, Count moves, Unscramble, Turn on the lights. [V from menu]

| Skill | Drill concept | Source of positions |
|---|---|---|
| Candidate-move generation | List every check, capture and threat (a "CCT" scan) | Any puzzle position; Stockfish confirms |
| Forcing-move calculation | Calculate a forcing line; answer a question about the end position | Puzzle data |
| Visualise k moves ahead | Given a position and 3-4 moves in text, tap the resulting piece's square | Generated from games |
| Blindfold / memory | Show a board 5 s, rebuild it | Generated |
| Find all legal moves | Count/tap legal moves for a piece | Generated |
| Compare candidates | Which of two moves is better, and why | Review data |
| Move order | Which order of two moves works | Puzzle data (zwischenzug, intermezzo) |

---

## 6. Proposed structure for the educational Library [R]

### 6.1 Principle

Learn -> understand -> see -> try with help -> try alone -> prove it -> repeat for speed. The library teaches; Woodpecker trains recognition speed. They must not
duplicate puzzles or progress: a lesson *ends* in a hand-off to a Woodpecker collection of the same motif, and a Woodpecker miss can point back to the lesson.

### 6.2 Seven-step lesson template

Every lesson uses the same steps so authors and players know what to expect. Each step has a type; the app already has the pieces for four of them.

| Step | Content | Exists in Ply? |
|---|---|---|
| 1. Idea | 1-3 sentences and one diagram | text only |
| 2. How it works | Annotated demonstration on the board (arrows, pieces highlighted) | `study.dart` reads PGN comments; arrows exist in analysis |
| 3. Worked examples | 2-3 positions played move by move with comments, ending at a real game for context | studies |
| 4. Guided practice | 3 puzzles with hints on and the theme named | lesson practice |
| 5. Independent practice | 4-6 puzzles, no hints, theme not named | lesson practice |
| 6. Knowledge check | 6 mixed positions: "which motif is this?" then play it | new |
| 7. Mastery | 8 of 10 first-try within a time cap; unlocks the lesson's Woodpecker set | new |

A lesson that fails step 7 loops back to step 4 with new puzzles, not the same ones.

### 6.3 Paths (about 45 lessons, not hundreds)

A path is a DAG of units. A unit is 2-5 lessons. **Prerequisites recommend, never lock** (a stronger player can skip; the app only hides a "start here" suggestion).

| Path | Units (lessons) | Prerequisites |
|---|---|---|
| 0. Foundations | Board vision (existing Board drills); piece values and exchanges; check, mate, stalemate; hanging pieces; "check your opponent's last move" | none |
| 1. Core tactics | Fork; Pin; Skewer; Double attack; Discovered attack; Double check; Trapped piece; Removing the defender | 0 |
| 2. Mating patterns I | Back-rank; Smothered; Anastasia; Arabian; Boden/double bishop; Opera; mate in 2; mate in 3 | 1 (fork, pin) |
| 3. Pulling pieces | Deflection; Decoy/attraction; Overloading; Clearance; Interference; X-ray | 1, 2 (back-rank) |
| 4. Timing | Zwischenzug; Quiet move; Counting forcing moves; Move order | 3 |
| 5. Combinations | Sacrifice (Greek gift, Nxf7); Exchange sacrifice; Queen sacrifice; Multi-motif chains | 3, 4 |
| 6. Defence | Only move; Perpetual check; Stalemate resource; Counterattack; Escaping mating nets | 2, 4 |
| 7. Endgame technique | Opposition; Key squares; Rule of the square; Triangulation; Lucena; Philidor; Fortress; Underpromotion | 0 (and endgame drills) |
| 8. Positional judgement | Weak squares/outposts; Pawn structure; Pawn breaks; Bishops; Prophylaxis; Space | 4 (needs candidate-move habit) |
| 9. Calculation and visualisation | CCT scan; Forced lines; Visualisation; Blindfold | any |
| 10. Advanced mating patterns | The remaining named mates | 2 |

### 6.4 Unit and lesson data [R]

A lesson is declarative data, authored once, not code. Suggested JSON in `assets/curriculum/` (same style as the opening TSVs):

```json
{
  "id": "fork",
  "path": "core-tactics",
  "title": "The fork",
  "tags": ["fork"],
  "requires": ["hanging-pieces"],
  "level": "beginner",
  "steps": [
    {"type": "idea", "text": "..."},
    {"type": "demo", "pgn": "...", "arrows": [["f7","e5"]]},
    {"type": "guided", "puzzles": ["lichess:00sHx", "lichess:0aB3c"], "hints": true},
    {"type": "independent", "query": {"tags": ["fork"], "rating": [800, 1100], "count": 5}},
    {"type": "check", "mixTags": ["fork", "pin", "skewer"], "count": 6},
    {"type": "mastery", "query": {"tags": ["fork"], "rating": [900, 1300], "count": 10}, "pass": {"firstTry": 8, "maxSecondsEach": 30}}
  ],
  "woodpecker": {"tags": ["fork"], "ratingFrom": 800, "size": 50}
}
```

Authored puzzle ids pin the demonstration and guided steps; `query` steps draw from the catalogue at run time but never repeat a puzzle already used in the same lesson.

### 6.5 Avoiding overload

- Show one **next lesson**, not a catalogue of 45. The shelf can still be browsable, as today.
- Collapse a path until the previous unit is mastered or skipped.
- Cap a lesson at about 10 minutes.
- Tie a lesson to **evidence**: when Insights or the blunder queue shows a recurring miss of that motif, surface that lesson, not the next in order.

---

## 7. The learning-to-Woodpecker workflow [R]

```
Lesson steps 1-7  --mastery pass-->  "Practise this motif" (one tap)
                                         |
                                         v
        CustomCriteria(themes = lesson.tags, rating from the player's estimate)
                                         |
                                         v
          Woodpecker collection (3 cycles, time targets, recognition prompt)
                                         |
                    missed twice (a "leech") ---> back to lesson step 4 (new puzzles)
                                         |
              completed cycle 3 --> retention schedule (1, 3, 7, 21, 60 days)
```

- **Entry:** the lesson's end screen offers one button. It builds the collection with the existing `buildCustomCollection` (themes = lesson tags, rating window around the player's estimate,
  excluding puzzles used in the lesson).
- **Do not require** lesson completion to open Woodpecker. A player who already knows the idea should be able to go straight there. The lesson link is a suggestion plus a post-hoc nudge.
- **Return path:** on a Woodpecker puzzle's result card, show "Lesson: The fork" when the puzzle's primary tag has a lesson and the player missed it twice.
- **Shared evidence:** one stats call answers "how is this player doing on `fork`?" across lessons, Woodpecker and blunders (section 8).

---

## 8. Lucas Chess vs Ply comparison

Status key: **I** implemented, **P** partial, **M** missing, **N** needs improvement, **X** not worth implementing.

| Area | Lucas Chess | Current Ply | Gap | Recommended improvement | Status |
|---|---|---|---|---|---|
| Within-set repetition | Expanding gaps 3,5,9,17 in one session [V Tactics.py] | 3 full cycles only | No first-learning reinforcement | Expanding gaps in cycle 1 | M |
| Multi-day Woodpecker | Not really; sessions | 3 cycles, same set | No time target, no re-queue | Time targets, leech list | N |
| Error handling | Roll back 1-4 positions; reinforcement at 10 misses | Retry/Reveal + refutation demo | Ply is better at teaching; weaker at consolidating | Leech list; do **not** copy rollback | N |
| Hints | Count as an error | Staged hints, lose first-try | Fine | Keep Ply's | I |
| Whole-line calculation | "Advanced mode" | Not available | Memorisation risk | "Calculate first" mode | M |
| Difficulty | Manual menu | Calibrated rating, +75/0/-100 rule | Ply ahead | Keep | I |
| Content volume | ~390,000 positions | 7,938 + downloads | Lucas has more depth per mate | Do not chase; improve theme coverage | P |
| Tactical themes | ~10 named + mates | 75 Lichess themes | Ply ahead | Add own tags for gaps | I |
| Multi-tag puzzles | One file = one theme | Multiple tags | Ply ahead | Add `kind` | I |
| Leitner / SRS | Leitner boxes (session spacing) | Blunder queue with day intervals | Only for own blunders | Extend to mastered puzzles | P |
| Daily test | Engine-graded avg centipawn loss | Insights per game | No daily micro-test | Optional "5-position check" | M |
| Speed training | "Turn on the lights" titles | Median time only | No speed target | Cycle time targets | M |
| Only-move training | Singular moves, 5 levels | `defensiveMove`, Habit drill | No dedicated set | Add "only move" collection | P |
| Visualisation | Several (blindfold, memory, count) | Coordinates only | Missing | New calc/visual track | M |
| Mate training | Mate in 1-7 + sets | `mateIn1..5` via themes, endgame mates | OK | Lesson layer | P |
| Endgames | Tablebases, Grafino/Perez/pawn sets | 103 play-out drills, Stockfish-verified | Ply ahead on play; behind on teaching | Lessons + named-position recall | P |
| Openings | Books, polyglot, repertoires | Opening trainer from own games | Different; Ply is personal | Keep; add repertoire import only if requested | P |
| Learn from own games | BMT from own analysis, manual | Blunder queue, habit drills, Insights | Ply ahead | Keep | I |
| Explanations | Label text only | Plain-English refutation sentence | Ply ahead; no concept teaching | Library expansion | N |
| Lessons / curriculum | None found | 8 lessons | Core gap | Sections 6-7 | N |
| Statistics | Run totals only | Per attempt, per theme | Ply ahead | Unified stats | I |
| PGN / databases | Rich | Import/export, studies main line | Lucas ahead | Variations in studies (P2) | P |
| Customisation | `.ini` per set | Custom collections | Different; Ply is friendlier | Keep | I |
| Player-made content | Personal training folders | Own PGN studies only | No personal puzzle sets | "Save as collection" from any puzzle list | M |
| Platform | Desktop (Qt) | Windows; Android build exists | | Mobile polish before big UI | P |
| Offline | Yes | Yes | | Keep; ship curriculum as assets | I |
| Licences | GPL-3.0 code; per-author content | GPL-3.0+; CC0 puzzles | | Do not import Lucas content | X |
| Lucas "Washing Machine", Transsiberian, Everest | Gamified long-term | none | Not examined in depth | Not recommended unless a gamified path is wanted | X |

---

## 9. Architecture

### 9.1 Constraints [R]

Keep Flutter, `dartchess`, JSON files with atomic writes. No new package for P0-P2. The existing `Attempt`, `Puzzle`, `CustomCriteria`, `buildCustomCollection`,
`themeStats`, and `BlunderStore` boxes are reused, not replaced.

### 9.2 Five components and how they connect

```
 Curriculum (assets/curriculum/*.json)  -- read-only, shipped
        | tags, requires, steps
        v
 Puzzle catalogue (starter CSV + puzzles.json)  <-- tags (Lichess + Ply layer)
        ^                 ^
        |                 |
 Practice engine ---- Woodpecker engine ---- Personal training (blunders, habits, leeches, retention)
        \                 |                  /
         \                |                 /
          +----  PracticeLog (append-only Attempts) ----+
                          |
                    StatsService (themeStats, mastery, recommendations)
```

1. **Chess Library** = Curriculum + `LearningProgress` (one file). Teaches and organises.
2. **Puzzle database** = existing catalogue, with a **tag index** built once at load (`Map<tag, List<Puzzle>>` sorted by rating) so `query` steps and collections are O(1) lookups.
3. **Practice system** = runs lesson steps 4-7. It produces `Attempt`s with `context = 'lesson:<id>:<step>'`.
4. **Woodpecker** = current collections/cycles. Add: per-cycle time target, optional recognition prompt, optional transfer swap, leech list.
5. **Personal training** = the blunder queue's box logic generalised to "retention items" (a puzzle id plus due date), fed from blunders, habit drills, leeches and mastered puzzles.

### 9.3 Shared data, no duplication [R]

- **One `Attempt` shape** for all of them (it already has everything needed). Add two optional fields: `context` (string) and `hintLevel` stays. Add a `PracticeLog` that appends attempts
  as JSON Lines (`practice.jsonl`); `training.json` keeps its structure for cycle management but, after migration, refers to attempts by index or id instead of embedding move lists.
- **One stats source.** `themeStats` already accepts any attempt list. `TrainingInsightsSource` becomes the interface that Insights, the Library and the recommender all read.
- **One puzzle identity.** `lichess:<id>` stays; `own:<fen>` and `habit:...` keep their prefixes. A puzzle may be in a lesson, a collection and the retention queue at once without copies,
  because progress is keyed by id in the log.
- **No second database of puzzles.** Lessons reference ids or tag queries; they never copy FENs, except authored demos, which are PGN assets.

### 9.4 Data models (Dart sketch) [R]

```dart
enum TagKind { motif, matePattern, goal, calc, defence, position, endgameTech, endgameMat, phase, length, origin }

class Tag { final String id; final TagKind kind; final String name; final int priority; }

class PuzzleTags { final String puzzleId; final Map<String, TagSource> tags; }   // derived primary tag

class Lesson {
  final String id, pathId, title, level;
  final List<String> tags, requires;
  final List<LessonStep> steps;           // idea | demo | guided | independent | check | mastery
  final WoodpeckerLink woodpecker;        // tags, ratingFrom, size
}

class LessonProgress {
  final String lessonId;
  LessonState state;                      // notStarted | learning | practising | mastered
  int stepReached;
  DateTime? masteredAt;
  List<int> checkScores;                  // knowledge-check results
}

class Attempt { ...existing...; String? context; }       // 'woodpecker:<col>:<cycle>' | 'lesson:<id>:<step>' | 'blunder' | 'habit'

class RetentionItem { final String puzzleId; int box; DateTime due; String origin; }  // generalised Blunder
```

Storage: `learning.json` (lesson progress), `practice.jsonl` (attempts), `retention.json` (items), `training.json` unchanged until migrated. Bump `schemaVersion` and use the existing `_migrate` pattern.

### 9.5 Mastery and recommendations [R]

- **Tag mastery** = a rolling score over attempts on that tag within the last N: first-try rate (weight 0.5), median time vs the player's baseline (0.3), recency and retention success (0.2). Shown as a plain word (learning, solid, automatic), not a number.
- **Recommendation order:** (1) a lesson linked to a recurring weak tag from Insights; (2) retention items due today; (3) next recommended lesson; (4) the next Woodpecker collection.
  The existing `weakThemes` rule (first exposures, minimum 8 attempts) is kept and extended to lesson steps 5 and 7.
- **Never** show puzzle performance as evidence about real games (the existing doc already takes this stance).

### 9.6 Mobile and offline [R]

- All curriculum text and demos ship as assets (offline). Estimated size: 45 lessons x about 6 KB text + demo PGNs = well under 1 MB.
- `_ReaderLayout` already stacks at under 860 px. Lesson steps should be built as single-column cards; the board stays at least 50% of the height.
- Tap-to-move must work as well as drag (already supported; verify on touch).

---

## 10. Prioritised roadmap

Complexity: S (days), M (1-2 weeks), L (a month+). "Before/after library" means relative to building the expanded curriculum.

### P0: fix and strengthen what exists

| # | Item | Why | Ply today | Dependencies | Complexity | Benefit | Before/after library |
|---|---|---|---|---|---|---|---|
| P0.1 | Fix theme data issues (`escape`, `discoveredCheck`, primary-theme mismatch with pack builder) | Wrong stats and weak-theme targeting | Section 2.6 | none | S | Correct stats | Before |
| P0.2 | Move lesson progress out of `settings.json` into `learning.json` | The library will outgrow a set of ids | `libraryDone` | none | S | Needed base | Before |
| P0.3 | **Lesson-to-Woodpecker button** ("Practise this motif") using existing `CustomCriteria` | Closes your main complaint cheaply | no link | P0.1 | S | High | Before (works with the 8 lessons) |
| P0.4 | Per-cycle time targets (shown, not enforced) | Restores a core Woodpecker element | median measured only | none | S | Medium-High | Either |
| P0.5 | Leech list: puzzles missed in two cycles must be solved first-try twice before the cycle ends | Reinforces forgotten puzzles | none | none | M | High | Either |
| P0.6 | Tag index at catalogue load, and a theme-first rebuild of the starter pack so rare themes (underPromotion, smothered, equality) have enough puzzles | Lessons need per-motif ladders | 45 per theme per band | pack tool | M | Needed by P1 | Before |

### P1: the Library

| # | Item | Why | Dependencies | Complexity | Benefit |
|---|---|---|---|---|---|
| P1.1 | Curriculum format (JSON) and renderer for 7 steps | The expansion engine | P0.2 | M | Core |
| P1.2 | Paths 0-3 (about 20 lessons) written and tested | Tactics foundation | P1.1, P0.6 | L | High |
| P1.3 | Knowledge check and mastery assessment | Proves recognition | P1.1 | M | High |
| P1.4 | Retention queue for mastered puzzles (reuse blunder boxes) | Replaces open-ended cycles | P0.5 | M | High |
| P1.5 | "Calculate first" mode | Anti-memorisation | none | M | High |
| P1.6 | Recommendation panel: lesson for recurring weakness | Personal training | `TrainingInsightsSource` wired to Insights | M | High |

### P2: broader ecosystem

| # | Item | Dependencies | Complexity |
|---|---|---|---|
| P2.1 | Paths 4-7 (timing, combinations, defence, endgame technique) | P1 | L |
| P2.2 | Transfer swap in cycle 3 and recognition prompt | P0.6 | M |
| P2.3 | Calculation and visualisation track (CCT scan, blindfold, find all legal moves) | none | M-L |
| P2.4 | Positional judgement exercises graded by Stockfish | Habit drill logic | L |
| P2.5 | Variations in PGN studies; personal puzzle sets "save as collection" | `study.dart` | M |
| P2.6 | Unified `practice.jsonl` and migration of `training.json` | P1.4 | M |
| P2.7 | Daily 5-position check (Lucas Chess daily test idea) using the player's own games | Stockfish | S-M |

### P3: long-term or experimental

- Own tag detectors (overloading, perpetual, stalemate trick) with engine-assisted heuristics; quality unknown, start curated only.
- Adaptive difficulty inside a cycle.
- Speed ladder with ranks (Lucas Chess "Turn on the lights" idea); only if testers want game-like motivation.
- Cloud sync / sharing sets (against the privacy stance; unlikely).

---

## 11. Ideas that may have been overlooked [R]

1. **Retire "cycle 3" as the finish line.** Replace "done" with "retained": a collection is finished when most puzzles pass a check 7 days later.
2. **Transfer score** as a headline number ("pattern transfers to 78% of new fork puzzles"). It answers the real question and discourages answer-memorising.
3. **Name the motif before moving** in Woodpecker cycles 2-3. Recognition, not recall, is what transfers.
4. **Use the player's own missed tactics as the lesson examples** ("here is a fork *you* missed in your game on 3 March"). Ply already stores review data with positions.
5. **Mirror-and-flip positions** as a cheap way to make the same pattern look new.
6. **Leeches deserve their own explanation.** When a puzzle is missed twice, show a short "why you keep missing this" card (wrong piece chosen, ignored a check, ...) from the stored attempt moves (`tried`).
7. **"Only move" collection** from `defensiveMove` + `equality`, modelled on Lucas Chess's Singular Moves, but with Ply's refutation demo.
8. **Opening lessons as concept + repertoire**, not memorised lines: the opening trainer already knows where the player leaves book.
9. **Study mode for the 12 or so highest-value mating patterns with real games** (Opera Game, Legal's, Morphy). Public-domain games are facts; check each PGN source before shipping.
10. **A weekly "Check-up" of 20 mixed puzzles** at the player's rating with no hints: a stable benchmark that separates "getting faster at these puzzles" from "getting stronger".
11. **Authoring tools matter.** 45 well-written lessons are the real cost. A small internal tool that validates lesson JSON (all ids exist, all tag queries return enough puzzles, every puzzle legal) should be part of the first library task.
12. **Be cautious about claiming outcomes.** The Woodpecker method is anecdotal in what I read ("not some magic bullet"); Ply's copy should not promise rating gains.

---

## 12. Sources

Ply (this repository): `docs/TRAINING.md`, `docs/DEVELOPMENT.md`, `README.md`, `CHANGELOG.md`, `pubspec.yaml`, `lib/training/*`, `lib/library/*`, `lib/ui/library/*`,
`lib/storage/settings.dart`, `lib/analysis/*`, `assets/puzzles/lichess_starter.csv`, `tool/build_puzzle_pack.js`.

Lucas Chess R6 source (`github.com/lukasmonk/lucaschessR6`, `main`, read via shallow clone with Git LFS skipped):
`bin/Code/Tactics/Tactics.py`, `bin/Code/Tactics/ManagerTactics.py`, `bin/Code/Tactics/WindowTactics.py`, `bin/Code/Leitner/Leitner.py`, `bin/Code/Menus/TrainMenu.py`,
`bin/Code/ZQT/WindowDailyTest.py`, `bin/Code/TurnOnLights/TurnOnLights.py`, `bin/Code/SingularMoves/SingularMoves.py`, `bin/Code/BestMoveTraining/BMT.py`,
`bin/Code/Analysis/AnalysisGame/AnalysisGameSaveTrainings.py`, `bin/Code/Resistance/Resistance.py`, `bin/Code/ForcingMoves/ForcingMoves.py`, `Resources/Tactics/*/Config.ini`,
`Resources/Trainings/**` (counted by script).

Web: `lucaschess.pythonanywhere.com` home page (menu names) and `/docs`; ChessBase Woodpecker articles (2018, 2022); Lichess puzzle database page and `lila` `PuzzleTheme.scala` / `puzzleTheme.xml`
(theme keys and descriptions, quoted in section 5).

Not obtained: Lucas Chess English Train guide (unreadable PDF); both Lichess Woodpecker/SRS blog posts (HTTP 403); Smith & Tikkanen's book.
