# Changelog

## Unreleased

### Changed name
- **Ply is now kiv**, with a new logo: a two-purple bishop that looks the same
  in dark and light mode. The first start copies your games, settings and
  progress from Ply; the old folder stays as a backup. The installer replaces
  Ply and its shortcuts.

### New layout
- **Today, Puzzle Training and Insights share one desktop layout**: cards side
  by side on a wide window, one column when it is narrow or the text is large.
- Bars that are compared share one scale that fits them, such as `0–40%`, with
  your rate in other moves marked and named on the spot.
- Today shows your focus habit beside today's training, which says how much is
  done and keeps a finished queue as a quiet green bar.
- These screens have softly rounded cards, buttons, badges and boards.
- Puzzle Training sets up in one view, with the time a day for each size, and
  shows what cycle 1 will hold before you start it.
- In Insights a failed update can be retried or closed, puzzle themes sit
  beside openings, and missed tactics you have solved are marked Reviewed.

### Tidied
- Card titles and their buttons line up on Today and Insights, dates read the
  same everywhere (`29 Dec 2026`), and the square names in Know the board are
  easy to read.
- With large text, the side menu keeps its labels whole, the player bars and
  habit rows no longer overflow, and Analyze's tabs, ratings table and
  eval bar score fit.
- On a narrow screen, habit and phase names in Insights show in full, and every
  screen fits a phone at twice the text size.
- The licences page names the Stockfish file your version really ships.

### Added
- **The sound themes are real recordings now.** Piano is a real upright, soft
  and warm, with the sound of each key coming back up, and
  Marble, Stone and Clockwork replace Retro, Electronic and Futuristic. Moves
  have several takes, so a long game does not repeat one sound, and finishing a
  Woodpecker cycle has its own. Board keeps its wooden
  tap, and its draw and puzzle cues are made of it too. No theme plays tunes:
  every cue is made of what the theme's pieces are made of.
- **Habit drills no longer repeat what you just solved.** They ask positions
  you missed first, then new ones, then those due again. A clean solve rests a
  position for 7, 21 and then 60 days, after which it is learned; a miss
  brings it straight back, and a hint never counts as clean. Today shows what
  is left, or that you are caught up.
- **Habit drills and Your blunders share one record per position**, so a
  result in one counts in the other. Records saved so far are merged, and the
  more urgent one is kept.
- **I know this** takes a position out of both for good, with Undo.
- **Keyboard shortcuts:** `1` to `5` open the sections and `,` opens Settings,
  on the top row and the number pad. In Analyze, `A`/`D` and `H`/`L` step like
  the arrows. In training, `Enter` or `Space` goes on, `R` resets and `H` gives
  a hint. Press `?` for the full list. In Analyze, `Space` now turns the engine
  on or off, and `P` plays the game through.
- **Your own boards and pieces**, in Settings → Appearance. Import a board
  theme (`.json`) or make one with sliders, and import a piece set from a
  folder or a `.zip` with twelve `.svg`, `.png` or `.webp` files. You see each
  on a board before it is saved, and a message names any missing piece.
- **Your blunders has a progress bar** on Today, like the Woodpecker cycle: how
  many of the day's positions you have solved, such as "6 of 12 solved today".
- **Two new piece sets, Voxel and Shogun**, beside Cburnett in Settings →
  Appearance → Pieces: little block figures with pixel faces.
- **Repertoires:** Train → Openings has a second tab for studies. Paste a
  Lichess study link, a YouTube link whose description has a study or PGN, or a
  PGN with variations (or open a file). kiv plays the opponent's moves across
  every branch, asks for yours, and shows the author's comments, arrows and
  coloured squares. Each position comes back after 1, 3, 7, 21 and 60 days, and
  one that occurs in several lines is asked once. A good move the study does
  not have is named as playable and never counts against you.
- **The game behind each position:** your blunders and habit positions show the
  opponent, the date and what you played. See that move on the board, step
  back up to two half-moves, or play why it failed. Repeating the move from the game
  is pointed out.
- **Catppuccin colours:** dark mode is now Catppuccin Mocha and light mode
  Catppuccin Latte, with Mauve for main buttons, the chosen section, focused
  inputs and the current puzzle. Charts and move ratings use the same palette.
  Your board colours are unchanged; **Mauve** is a new choice in Settings.
- **A bigger Library:** 38 lessons (was 8) on six shelves: core tactics,
  discoveries and lines, pulling pieces, timing and quiet play, checkmate
  patterns, and pawns, kings and defence. Lessons are now a list; beside it,
  one large preview shows the chosen idea with an arrow and **Play the idea**
  plays it. Pick a shelf at the top. Earlier lessons and your progress are
  unchanged.
- **Train this idea:** each lesson can open a collection of about 50 puzzles
  with its idea, at your level.
- **Many more puzzles:** about 38,800 are included (was 7,938), with at least
  1,000 for every theme. Mixed collections still use the everyday puzzles
  first. The theme picker lists every theme, in alphabetical order.
- **Several collections at once:** start a new one whenever you like, also from
  **Train this** in Insights. A bar at the top of Train lists the open ones;
  each keeps its own place and they never share puzzles.
- **Choose the themes of your next collection** on the new-collection screen.
  When your level has too few puzzles of them, the rating range widens (by up
  to 500 points each way) and kiv says so.
- **Leech drill:** puzzles you missed in two cycles are listed after each cycle,
  with a short drill that asks for each to be solved cleanly twice in a row. It
  does not touch your cycles or rating.
- **Time targets:** cycles 2 and 3 show a time to aim for per puzzle and how
  many first-try solves are on target. It is a guide only.
- **Missed mistakes come back:** a position you get wrong in "Learn from your
  mistakes" joins **Your blunders**.
- **Move speed:** Settings has **Slow**, **Normal** and **Fast** for replays,
  demonstrations, trainer replies and the Analyze play button.

### Changed
- **Today** stacks its cards in one column, as wide as Insights.
- **Opening mistakes are real mistakes:** a move is only listed when it is
  outside the opening book and lost at least 12 points of winning chances.
  Good moves outside the book are left alone, in Today too. The fix drill plays
  up to your mistake and accepts any sound move. Games must be analysed first;
  the trainer offers to do that.
- **Games are saved by default:** games you analyse stay in Games on this PC,
  with their analysis. If saving was off it is switched on once, unless you had
  also hidden the banner about it. Turn it off in Games or in Settings.
- **The answer stays hidden:** after a wrong move in a habit drill or in "Learn
  from your mistakes", the best move is no longer shown. **Try again**, ask for
  a **Hint** (first the piece, then the move) or **Give up** to see it.

### Fixed
- **Learn from your mistakes** answers your move again. On the desktop layout
  the puzzle was drawn on a tab you were not looking at, so a wrong move seemed
  to do nothing. Each mistake now opens as a puzzle on its own screen, and a
  move about as strong as the engine's also passes.

## 1.10.0 — A daily plan, and a clearer look

### Changed
- **New look for the numbers:** Today, Train, Insights, Games and Analyze share
  one set of charts, with a green accent for the main button and the open
  section, and a fine border around every card, in dark and light mode.
  Animations are off when Windows asks for that.
- **Today** uses two columns in a wide window, with your training on the right.
- **Import** in Games is at the top of the page, so it no longer covers the
  accuracy of a game at the bottom of the list.
- **Settings** keeps to a readable width, and opens the engine's depth, lines
  and time limit directly. Labels and notes across the app are shorter.
- Every rate bar now runs from 0 to 100%, so 16% fills 16% of it. A line marks
  your rate in other moves and a badge shows the change in points.
- **Accuracy over time** names the game under the pointer, and the latest value
  no longer covers the chart. Drag along **Winning chances** in Analyze to move
  through the game.
- **Missed tactics** in Insights shows six positions, with **View all** for the
  rest. Point at one to review it or practise just that position; the
  opponent's last move is marked.
- The puzzles of a cycle show their result, number and time when you point at
  them, and saved games show your accuracy as a small bar.
- **Think first** in habit drills now lasts 10 seconds instead of 5, also
  covers time-trouble positions, and shows a progress bar. Choose Off, 5, 10
  or 15 seconds at the top of the drill; Ply remembers it. You can draw arrows
  and circles while you wait. **Skip wait** is gone.
- **Five sections instead of seven:** Today, Analyze, Train, Insights and
  Games. Analyze is the analysis board with PGN and FEN import; Games holds
  your saved games (before: History), PGN studies and the player database. The
  lessons and board drills are under **More**, and Settings is the gear at the
  bottom left.
- Opening a game from Today, Games, Insights or a notification goes to
  **Analyze**, with a way back to where you were. From Today and Games, a game
  not analysed yet is analysed right away, also when another one was still
  being analysed.
- **Your blunders** asks for at most 12 positions a day, recent and costly
  mistakes first, so a big import no longer leaves hundreds to solve at once.
  **Practise more** goes on after that.
- Starting Ply while it is already running shows the running window instead of
  opening a second one.
- **New Board sounds:** pieces are crisper, with the recording's hiss, rumble
  and 20 ms of leading silence removed. Capture, castling, promotion, check,
  checkmate, draw and puzzle feedback each have their own redesigned sound.
  Checkmate is a king toppling over.
- Every sound in every theme is set to a measured loudness, so checkmate and
  puzzle chimes no longer jump out and switching theme no longer changes the
  volume.
- Puzzle and lesson verdicts now let you hear your own move land first.
- Lower delay: the audio device stays awake between moves, uses a smaller
  buffer and builds sounds at startup. Interrupted sounds fade, not click.

- Reviewing your games in bulk from Insights now adds your mistakes and
  blunders to **Your blunders**, as analysing a single game already did. The
  same position is never added twice. Games you reviewed before this version
  are gone through once, in the background, the first time Ply starts.
- New puzzle collections aim at weaknesses found in your games as well as the
  themes you miss in puzzles, and **Train this** in Insights narrows to the
  themes you miss.

### Added
- Draw arrows (right-drag) and circles (right-click) on the board in habit
  drills, puzzles, opening fixes and lessons.
- **Today**, the first screen: your last game with its result, accuracy and key
  moments; one habit to work on, with its rate now against when you pinned it
  and five drills; and the day's training: your blunders, a block of 15
  Woodpecker puzzles and, when it keeps going wrong in recent games, an
  opening to practise.
- **Your new games come in by themselves:** Ply looks for games you have
  finished on Chess.com or Lichess when it opens and when you come back to it,
  saves them, analyses them and adds your mistakes to Your blunders. It never
  asks for a game that is still being played. The account you set Insights up
  with is used, or the one with the most reviewed games; choose others in
  Settings → Profiles & privacy.
- **Minimize to tray and watch for games** (Windows, on once an account is
  used): closing the window keeps Ply by the clock, where it checks about once
  a minute and shows a silent notification when a game is analysed. Click it to
  open the review. The analysis uses one low-priority thread. Right-click the
  icon to quit.
- **Puzzle themes in Insights:** your first-try rate for each theme, from your
  level test, the first cycle of every collection and your own blunders, with
  a button to train a weak one. Each possible weakness also shows how you do
  on matching puzzles.
- Sounds for the opening trainer's replies, stepping through engine lines,
  and an endgame move that throws the result away.

## 1.9.0 — Fix your habits, and see why a move fails

### Added
- **See why a wrong move fails:** in Habit drill, Your blunders, puzzles,
  Quick fix and the Library lessons, a wrong move now plays out on the board.
  The opponent's best reply slides in with an arrow, the piece that is lost or
  the king that is mated is marked, and one plain sentence says why, such as
  "Walks into a fork winning your Rook." It takes about half a second a move.
  Click the board, press Esc or Space, or press **Try again** to stop it and
  go back to your turn. **Show best move** plays the better line. It is worked
  out on your PC from Stockfish and the board; nothing is sent anywhere, and
  it is skipped while a review is using the engine. A new Settings switch,
  **Demonstrate why wrong moves fail**, turns the automatic playback off; a
  **Why?** button then plays it when you ask.
- **Habit drills:** a habit in Insights opens a short drill on positions from
  your own games where it happened. Quiet positions have several good moves,
  so a move passes if it is Stockfish's choice, or within 3 points of it and
  not the habit again; a fine move that repeats the habit gets one free retry.
  Rushed positions start with a five second **Think first** pause (**Skip
  wait**). A right move shows a green tick and the puzzle chime, a wrong one a
  red cross, a shake and the demonstration above. There is a Hint, Try again,
  Give up and Analyse position, and a row of dots shows how the drill is going.
  Missed positions join your blunders.
- **Quick fix:** 12 matching puzzles for a habit. It never changes your
  collection, rating or cycles.
- **Smarter Insights:** Ply now looks for 13 habits, for example releasing
  tension early, pushing pawns in front of your king, a king left in the
  centre, a passive king in endgames and ignoring threats. Each is compared
  with your other moves in similar positions, and is only named when there is
  enough evidence. Games with clock times (Lichess downloads keep them) also
  show rushing critical moves and time-trouble mistakes. Pin a habit as your
  focus to see how it changes. Some habits link to the Opening trainer, which
  works offline from your saved games, or to a matching endgame drill.
- **More endgame drills:** six groups (Checkmates, Pawn, Rook, Minor piece,
  Queen and Imbalances) with 29 topics and more than 100 positions, each
  checked with Stockfish. You either win or hold the draw, and your progress
  is saved on this PC. This replaces the seven textbook endings.
- **Analysis:** right-drag draws arrows and circles on the board, the mouse
  wheel steps through moves, and a blocked piece says why. Hover the evaluation
  graph to see the move.
- **Smaller additions:** analyse a finished puzzle on its own board, analyse
  from any section and go back to it, a speaker button to mute puzzle sounds,
  a labelled study board, the Board drills as separate pages, and a history
  banner you can hide.

### Changed
- **Look:** a calmer, flat desktop design with neutral greys, a narrower
  navigation rail, Training in pages behind a hover menu, one move-feedback
  strip and a quieter Game Analysis panel, new Insights charts and a new
  knight logo. Light mode is crisper: stronger panel edges and selected
  segments, a framed evaluation bar, and move colours dark enough to read
  easily.
- **License:** Ply's own code is now offered under the GNU GPL version 3 or
  later, credited to Simpledog1 (see `LICENSE` and `NOTICE`). Versions up to
  1.8.0 stay available under the MIT License they were released with.
- **Sounds:** the Classic and Wooden styles are gone (a saved choice of either
  falls back to Board). The Board check is now the move tap followed by two
  soft rising dings, so it sounds like part of the same set but still rings
  like a check.

## 1.8.0 — Your own collections, and Insights that set themselves up

### Added
- **Custom collection:** build your own puzzle collection in Training. Choose
  how many puzzles, the lowest and highest rating, the themes and whether
  puzzles from earlier collections may come back. Ply shows how many puzzles
  match before you start; you still solve the collection three times.
- **Review my games** in the player database: Ply reviews the last 25, 50,
  100 or 200 games with the engine in the background, with progress and Stop.
  Finished games stay saved on this PC (this turns on local history).
- **Guided Insights set-up:** pick your Lichess or Chess.com account and how
  many games, press Start, and Ply downloads, reviews and shows the report.
  Later, **Update** reviews only the new games.
- **Train this:** a recurring weakness in Insights opens a custom collection
  with matching themes and your puzzle rating filled in.

## 1.7.0 — Train the board, openings and endings

### Added
- **Board** section: study a labelled board and the notation, then drill
  finding squares, naming them, their colours and reading moves.
- **Your own blunders:** mistakes and blunders from games you analyse become
  puzzles in Training and come back at growing intervals. They are saved on
  this PC, even with history off.
- **Opening trainer:** practise the openings from your recent Chess.com or
  Lichess games and see where you most often leave known theory.
- **Endgame drills:** seven textbook endings to play against Stockfish.
- **Show the threat** in analysis (button or T).
- **Player database:** type a Lichess or Chess.com name to see their openings
  and results as White and Black, and open any of their games. Choose the
  last 100, 500, 2,000 or all games.
- **Analyse this puzzle** after solving or giving up.

### Changed
- The puzzle "Solution" button is now **Give up**.
- The installer includes the Microsoft Visual C++ runtime, so there is
  nothing else to install first.

## 1.6.0 — Learn from your mistakes

### Added
- **Learn from your mistakes:** after a review, replay the positions where
  you made a mistake or blunder and find the better move, with a hint, the
  solution or skip.
- The board follows the game while it is being analysed, until you move or
  navigate yourself.
- Pieces slide to their new square instead of jumping.
- Board sound theme, a recorded piece tap, now the default for new installs.
- Stepping through a game plays the sound of each move.

### Changed
- Stockfish runs at idle CPU priority on Windows, so games and other apps
  get the processor first.
- Live analysis pauses while Ply is not the window in front and resumes when
  you return.

## 1.5.1 — Sound reliability

### Fixed
- Sounds could stay silent for the whole session if the audio engine failed
  to start once (no device yet, device busy or switching). The engine now
  retries on the next sound, and audio errors are logged instead of hidden.

## 1.5.0 — Redesign, sounds and the Chess Library

### Changed
- New look: warm dark surfaces, Roboto bundled, a navigation rail on the
  left in place of the top bar, and a larger board.
- Player cards around the board. For Chess.com games both players' profile
  pictures, titles, names and current ratings appear automatically (Lichess:
  title, name and ratings), cached for offline use. Other games get a neutral
  picture.
- The Forest board colours no longer resemble Chess.com's, as its API terms
  ask.
- Puzzle Training shows a three-cycle path, a map of the cycle's puzzles, a
  result strip while solving, the first-try streak and training days.
- Insights has a focus card, tiles and bars. The calculations are unchanged.

### Added
- Chess Library: eight tactics lessons with practice positions, and reading
  annotated PGN studies.
- Sounds for chess and puzzle events with six themes, volume and category
  settings (replaces the system beeps in training).
- Four board colour styles.

## 1.4.1 — Puzzle move feedback

### Fixed
- A wrong move in a puzzle no longer seems to do nothing: it stays on the
  board for a moment in red with a cross, the board shakes briefly,
  "Incorrect move. Try again." appears, and the piece goes back. With
  "Show the solution" selected, the wrong move is shown and then the
  solution is played out move by move, with an arrow before each move.

### Changed
- Correct moves are marked green with a tick before the reply; a solved
  puzzle says so ("Puzzle solved!").
- While feedback plays, the board and the Hint / Reset / Solution / Skip
  buttons ignore input, so quick extra clicks or drags cannot slip
  through. Clicks and drags get the same feedback.
- The Solution button replays the solution step by step instead of
  jumping to the end.

### Added
- Optional sound effects for wrong and solved moves (Training settings,
  off by default).

## 1.4.0 — Puzzle Training (Woodpecker method)

### Added
- **Training** section: tactics training with the Woodpecker method. Set up
  once (optional rating and its source, collection size, wrong-move
  behaviour, hints), calibrate with 12 adaptive puzzles (or skip), then
  train a fixed collection of 50, 100 or 200 puzzles over three cycles.
  Each cycle replays the same puzzles in a new, saved order that mixes
  themes and difficulty; training resumes where it stopped after a
  restart.
- Solving screen with the board as the focus: the opponent's replies are
  played for you, any checkmate counts, Retry or Reveal after a wrong move,
  three hint levels, Reset, Solution, Skip, a timer, and after each puzzle
  the idea, the full solution, time, mistakes and hints.
- Dashboard, cycle results (cycles and themes compared) and collection
  results (improvement, themes still hard, how the next collection
  changes). Collection history stays available.
- Personalised collections without any AI service: an estimated puzzle
  level from calibration and first exposures, weak themes only with enough
  evidence (70% general / 30% targeted), difficulty that moves with both
  accuracy and speed, and new puzzles in each collection. Not enough
  puzzles is explained, never hidden.
- 7,938 puzzles from the CC0 Lichess puzzle database ship with Ply (offline
  from the start); more can be downloaded from Lichess by theme or imported
  from a Lichess puzzle CSV, each validated move by move.
- Settings → Profiles & privacy: delete puzzle training data.
- `docs/TRAINING.md` documents the design, the data files and the rules.

## 1.3.1 — Game loading in the analysis panel

### Changed
- Site, username and **Load games** moved from the top bar into the Game
  Analysis panel (Your games view), above the games list. The top bar now
  holds only the Ply name and the section tabs, aligned to the right.

## 1.3.0 — Board left, Game Analysis panel right

### Changed
- **New desktop layout**: the board takes the left side and grows with the
  window (player names and ratings above and below it); everything else
  lives in one **Game Analysis** panel on the right: a tool row (your
  games, analyse / deeper review / stop, flip, settings, share, save,
  more), a **Report | Analysis** switch, and the move buttons at the bottom.
  The separate games column and the controls under the board are gone.
- **Report**: winning-chances graph (follows the shown move, click to
  jump), each player's accuracy, a classification table per player (click
  a count to go to that player's next move of that kind), key moments and
  learning points.
- **Analysis**: the move card, a new **Best for … now** row (Stockfish's
  move and line for the position on the board, and how the game's move
  compared), the live engine and the move list with the what-if line.
- **Your games** (the back arrow): recent games plus Paste PGN, Open PGN and
  FEN. Loading games shows it; opening a game shows its report; a what-if
  move shows the Analysis view.
- The top bar hides its tagline on windows narrower than 1280 px so the
  section tabs stay visible.

## 1.2.1 — What-if line in the move list, sharper board

### Changed
- The what-if line is shown inside the move list on the right, in an
  amber block under the game move it branches from, with its own Undo and
  Back to game. Its moves can be clicked to show their positions. The bar
  under the board is gone.

### Fixed
- Blurry board and pieces: the board was sized and placed on fractional
  pixels, so every square edge and piece outline was smeared across two
  pixels (at every Windows display scaling). It now snaps to whole physical
  pixels at any window size and scaling.
- An engine reporting the null move `0000` as its best move no longer
  breaks the board's suggestion arrow.

## 1.2.0 — One-screen analysis and move feedback

### Added
- **Move card**: the shown move's rating in plain words (Best, Excellent,
  Good, Inaccuracy, Mistake, Blunder…), the evaluation before → after with a
  short description ("White is better"), Stockfish's move with **Show line**,
  and what follows. It updates on every step through the game, and shows an
  honest pending state ("Checking your move…", "Analysis not available yet")
  instead of a guess.
- **What-if moves**: moving a piece on an analysed or loaded game starts a
  separate line, labelled *Your what-if move*. Stockfish checks the new
  position in the background at the review's depth, reusing the stored
  analysis for everything else. **Undo** (Backspace) and **Back to game**
  (Esc) return to the game; the game and its review are never changed.
- Results of background checks are cached per position, and outdated
  searches are stopped when you move on, so a result cannot appear on the
  wrong move.

### Changed
- **The game review is on the analysis screen.** The Review tab and the
  separate report page are gone; summary, winning-chances graph, key
  moments, well-played moves and learning points sit under the move list
  (collapsible) and jump to their positions on the board.
- **Redesigned interface**: refined dark and light themes, bordered panels,
  a clearer Analyse game button with progress, a two-column move list with
  quality symbols and tooltips, a what-if bar under the board, a welcome
  card, tooltips on secondary controls, and layouts checked at 1366×768,
  1440×900 and 1920×1080.
- Moves played on a new board or FEN position are also checked in the
  background; once a game is analysed, board moves become what-ifs.
- The live engine is keyed to the shown position, so it never shows a line
  for a different position after you switch lines.


## 1.1.0 — Windows desktop app

### Added
- **Windows desktop app** (`Ply.exe`) with an installer (`Ply-Setup-1.1.0.exe`,
  per-user, no admin rights) and a portable zip. Stockfish 19 for Windows is
  bundled.
- **Profiles**: pick Lichess or Chess.com, type a username, load recent public
  games. Profiles are keyed by site + username, remembered between sessions,
  and only saved once the site confirms the account exists.
- **Paged game loading** with "Load more" (Lichess game export with a time
  cursor; Chess.com monthly archives fetched only as needed), a 10-minute
  in-memory cache, cancel, and clear messages for unknown users, rate limits,
  outages and offline use.
- **Desktop layout**: top bar, recent games | board | analysis panel with
  Moves and Review tabs; keyboard navigation (←/→, Home/End, F, Space, E).
- **Review tab** with key mistakes (played move, best move, evaluation
  before → after, engine line, jump buttons) and **learning points** from the
  game: missed or allowed mates, back-rank mates, hanging pieces, missed
  forks and tactics, king safety, missed defences, slipped wins, poor
  exchanges, opening errors. **Deeper review** at depth 20 on demand.
- Insights count learning points across saved games and only call one
  recurring with enough evidence (3+ games out of 5+ reviewed).

### Changed
- **Local history is now optional and off by default.** Games and analysis
  stay in memory until Ply closes. When turned on, reviewed games are saved
  locally; a profile's data, or all history, can be deleted in Settings.
- The Games tab is now **History**.
- Windows data lives in `%APPDATA%\Simpledog1\Ply`, never in the install
  folder.

### Fixed
- Chess.com lists the current month in a player's archive index but can
  answer 404 for it, which Ply reported as "player not found". Missing
  months are now treated as empty.

## 1.0.0 — Android

First release: Stockfish 19 on the phone, board with Cburnett pieces,
PGN/FEN import and export, game review with Brilliant / Critical / Best /
Excellent / Good / Theory / Inaccuracy / Mistake / Blunder / Forced
classifications, local game library and Insights.
