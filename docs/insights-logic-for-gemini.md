# How Ply's Insights works (complete logic)

Ply is an offline-first Windows chess app (Flutter, `dartchess`, local Stockfish).
**Insights** answers: *what keeps going wrong in my own games, and is my fix
working?* It never guesses. Everything is computed from Stockfish evaluations of
the user's own moves in fully reviewed games, board geometry and the PGN clock
times, and a habit is only named when there is enough evidence.

Source files (all under `lib/`):

| File | Role |
|---|---|
| `analysis/bulk_review.dart` | Downloads games, reviews them in the background, fills in clocks |
| `analysis/review_runner.dart` | Runs Stockfish over every position of one game |
| `analysis/review.dart` | Classifies each move (best, mistake, ...), tags, phases, accuracy |
| `analysis/lessons.dart` | Turns errors into named learning points |
| `analysis/stats.dart` | Fisher's exact test, Wilson interval, "clearly higher / lower" |
| `analysis/habits.dart` | The 13 habit detectors and their aggregation |
| `analysis/habit_copy.dart` | Wording for habits (every number comes from the stats) |
| `analysis/insights.dart` | The six weaknesses, per-game cache, the report |
| `analysis/insights_controller.dart` | Builds the report in short slices, off the screen's build |
| `training/remediation.dart` | Habit -> training: own positions, quick fix, trainers |
| `training/habit_drill.dart` | The drill on the player's own positions |
| `training/focus_store.dart` | The pinned habit and its before / after |
| `training/blunder_store.dart` | Spaced repetition of failed positions |
| `ui/insights_*.dart` | The screen: focus hero, habits, overview, actions |

## 1. Data pipeline

1. **Account.** Site (chess.com or Lichess) and username, remembered as a profile.
   Public games only.
2. **Download** (`BulkReviewer.start`, also used by **Update**). Lichess pages of
   100 (with `clocks=true`), chess.com pages of 200. Each PGN is parsed; variants
   and broken records are skipped. The user's colour is found from the `White` /
   `Black` header. Games already stored are reused (matched by game id).
   A stored game without clock times gets the PGN of the fresh download (same
   moves, so its review stays valid). This write is best effort.
3. **Clocks.** `ChessGame.clocks` keeps the `[%clk]` comment of every ply
   (Chess.com `0:02:58.6`, Lichess `{ [%eval -0.15] [%clk 0:01:00] }`), and
   `toPgn` writes them back. Bullet (under 3 minutes estimated), daily
   (`1/86400`) and games without clocks are left out of the clock detectors.
4. **Review** (`runReview`). Every position at the same fixed depth (default 14),
   **MultiPV 2**. Stored per position: eval, depth, best move, up to 10 PV moves,
   eval of the second-best move. A review is `complete` only when every position
   is analysed and it belongs to a game only if the move list is identical.
5. **Report.** `InsightsController` analyses each game once (`InsightsCache`,
   keyed by game, PGN, review, thresholds, options, book) in 12 ms slices and
   publishes the report when all games are done. Nothing is computed in `build`.

## 2. Evaluation scale

- Evals are stored from White's point of view. Everything is compared as **win
  percentage for the mover**: `50 + 50 * (2 / (1 + exp(-0.00368208 * cp)) - 1)`,
  cp clamped to ±1000, a mate is 100 for the mating side.
- `loss` of a move = `max(0, winBefore - winAfter)`; zero if the move is the
  engine's best, forced, or book theory.
- Per-move accuracy is Lichess's formula of the same win-% drop.

## 3. Move classification (`reviewMove`)

Forced, theory, brilliant, critical (best move at least 10 points better than
the second), best, then by `loss`: `>= 15` blunder, `>= 10` mistake, `>= 5`
inaccuracy, `>= 2` good, else excellent. Tags: `missedMate`, `allowedMate`,
`missedWin` (70% or more dropping to 55% or less), `tacticalMiss` (a serious
error where the best move was a capture, check or promotion). Phase: endgame at
most 6 pieces besides kings and pawns, opening in the first 10 moves, else
middlegame. Book, forced and theory moves are not decisions and are left out.

## 4. Learning points (`findLessons`)

Eleven kinds (missed mate, back-rank weakness, allowed mate, hanging piece,
missed fork, missed tactic, king safety, missed defence, let a win slip, poor
exchange, opening mistake). Each error yields at most one, the first rule that
matches, built only from engine output.

## 5. Statistics: matched comparison

Every claim compares moves **in a situation** with the user's **other moves**,
counting the **same severity of error** on both sides, so a narrow category is
never judged against a broader or milder baseline.

- A claim needs hits, exposed moves, comparison moves, games and a test:
  `clearlyHigher(hits, exposed, compHits, compN)` = rate at least `ratio` times
  the comparison rate **and** a one-sided Fisher exact p-value of at most 0.10.
  Fisher is exact, so it stays honest with small counts.
- Evidence labels: **Not enough data** (too few reviewed games, exposure or
  comparison moves), **Not observed**, **In line**, **Recurring** (at least 3 hits
  in at least 3 games and clearly higher).
- `minGamesForInsights = 5` reviewed games before any verdict.

### The six weaknesses (ratio 1.25, 30 moves)

| Weakness | In the situation | Hit | Compared with |
|---|---|---|---|
| Tactics | best move was a capture / check / promotion, or a mate was missed | serious error or missed mate | serious errors in other moves |
| Defence | 20-40% winning chances, or allowed a mate | serious error or allowed mate | serious errors from 40% up |
| Converting advantages | 70% or more | serious error | serious errors from 10% to 70% |
| Opening | first 10 moves | any error | any error elsewhere |
| Quiet middlegames | balanced middlegame, best move not forcing | any error | any error elsewhere |
| Endgame | at most 6 pieces | any error | any error elsewhere |

(The old version compared narrow hits with the share of *all* serious errors, so
Tactics could almost never be Recurring.)

### The 13 habits (ratio 1.4)

Each habit has a trigger (the situation), a hit, and a comparison group that
differs only in the trigger. Minimum exposed / comparison moves in brackets.

| Habit | Trigger | Hit | Notes |
|---|---|---|---|
| Rushing critical moves (10 / 3) | critical position (gap to 2nd best >= 10), spent <= 5 s and <= 3% of the clock, not a recapture | loss >= 5 | needs clocks, not move 1 |
| Time-trouble errors (20 / 20) | clock before the move under min(60 s, 15% of base) | loss >= 10 | needs clocks, 10-90% positions |
| Second mistakes | one of the next 3 own moves after a loss >= 10 | loss >= 10 | |
| Releasing tension early | equal trade initiated in a quiet middlegame, not in check | loss >= 5 and best move not forcing | |
| Shield-pawn pushes | non-capturing f/g/h (a/b/c) pawn push, king castled | loss >= 5 | static check |
| King left in the centre (15 / 20) | move 11+, king on d/e/f of its back rank | loss >= 10 and reply is a check or on d/e/f | static check |
| Passive king | queenless endgame, engine wants a king move | moved another piece, loss >= 5 | |
| Not simplifying when ahead (8 / 20) | 75%+, best move an equal trade | played something else, loss >= 8 | static check |
| Not punishing blunders (8 / 20) | opponent's last move lost >= 12 | loss >= 10 | |
| Ignoring threats (8 / 20) | a hanging piece was threatened (null move, never in check) | loss >= 10 and reply wins it | static check |
| Piece blind spot (8 / 20) | serious error whose refutation is a forcing move | which enemy piece made it | static check, per piece |
| First moves out of theory (9 / 20) | first 3 own moves after the book ends | loss >= 5 | per colour and opening |
| White and Black gap (100 / 100) | moves with one colour | loss >= 10 | 8 games per colour |

Habits found by a static check say "estimated" in the UI. Drilling positions
does not train clock management or the reaction after a mistake, and the UI says so.
Openings are named from the PGN `Opening` header, then the opening book, then
the Chess.com `ECOUrl`, then the `ECO` code.

## 6. Fixing it

- **Habit drill** (`HabitDrill`): up to 8 positions (a "5-minute" set) or all of
  a habit's, newest game first. An answer passes when it is the engine's best
  move, or at most **3 win-% points** worse (a depth-14 search of the resulting
  position, same depth as the review) **and** not the habit again. A fine move
  that is the habit gets one free retry. The game move fails at once. Reset or
  skip drops a running check and ignores its late answer. On rushed positions
  the board is locked for 5 s (with "Skip wait"). If the engine is busy, only the
  best move passes.
- **Failed positions** join the blunder queue (1, 3, 7, 21, 60 days). They are
  practised with the same grading. Bulk Insights reviews never add to it.
- **Quick fix**: 12 puzzles for the missed-punish, ignored-threat and
  piece-blind-spot habits (for a piece: puzzles that piece wins), near the
  calibrated puzzle rating, else the median of the player's own Elo, else 1200.
  It leaves the Woodpecker collection, the rating estimate and every cycle alone.
- **Trainers**: the Opening Trainer opens on the colour and opening, from games
  saved on this PC (offline); the endgame drill opens on the category matching
  the material of the player's own error.
- **Focus** (`focus.json`): the pinned habit, its rate when pinned, and drills
  done. Only games **started after** pinning count. At least 5 new games and
  enough exposure are needed; "improved" is a clearly lower rate than at the
  start; "resolved" needs 8 games and a rate back to the comparison rate.
  Drills are shown, never credited as the cause.

## 7. What the screen shows

Update row (account, games, Update, Change account, a note when no clock times
are saved), then **Current focus** (the pinned or suggested habit, with its
numbers, "Start 5-min Fix Drill", "Review N positions", a quiet remedy button
and the before / after bars), **Detected habits** (one row each: rate against
the comparison rate, games, Fix; expandable to game snapshots, the sentence
about what triggered it, drill and remedy buttons, Pin as focus; the unproven
ones under "Still gathering data (N)" with sample progress), **Overview**
(games, score, accuracy, by colour, by phase, errors per game), accuracy over
time, openings with repeated early errors (Train opening), missed tactics
(Drill all missed tactics), the six areas (with Train this), learning points
and pinned positions.

## 8. Design principles to preserve

- Offline after the download; data stays on the PC (JSON, atomic writes).
- Honest evidence: no habit without enough games, hits and exposure; always
  compared with the user's own other moves, with an exact test.
- Everything is explainable from engine output, board geometry and the PGN; no
  invented advice, no language model.
- The background review and the report must not freeze the UI.
- Estimates (phases, "forcing", sacrifice, fork, hanging piece, pawn shield)
  are simple static checks, not a full exchange evaluation; the UI says so.
