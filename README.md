<p align="center">
  <img src="assets/brand/kiv-logo-horizontal.svg" alt="kiv" width="240">
</p>

<p align="center">
  A free chess app for Windows that shows you where your games went wrong,<br>
  and helps you stop making the same mistakes.
</p>

<p align="center">
  Created by <a href="https://github.com/Simpledog1">Simpledog1</a> ·
  Free software under the <a href="LICENSE">GNU GPL v3 or later</a>
</p>

Load your games from Chess.com or Lichess, or open any PGN file. Stockfish,
one of the strongest chess engines, checks every move on your own computer.
You see what to play instead, practise tactics, and read short lessons. There
is no account to create and nothing to pay.

- ♟️ **Understand your games:** every move rated, with the better move shown
- 🔀 **Try "what if?":** move a piece and find out whether your idea works
- 🧩 **Train tactics:** solve the same puzzles three times until you see them instantly
- 🔁 **Learn from your own blunders:** they come back as puzzles until you stop repeating them
- 🧠 **Fix your habits:** Insights names what keeps going wrong, and a short drill on your own positions helps you stop
- 👀 **See why a move fails:** a wrong move plays out on the board, with a plain sentence saying why
- 📖 **Practise openings and endings:** drill the openings you really play, and endgames against Stockfish
- 📚 **Study:** 38 short lessons with positions to solve, plus your own PGN studies
- 🔒 **Private:** your analysis stays on your PC; no account, no tracking

![kiv showing a game: the board on the left, with accuracy and move ratings on the right](docs/screenshots/desktop_report.png)

## Contents

- [A look around](#a-look-around)
- [What you can do](#what-you-can-do)
- [Install kiv](#install-kiv)
- [Your first game](#your-first-game)
- [Chess words in plain English](#chess-words-in-plain-english)
- [Questions](#questions)
- [If something goes wrong](#if-something-goes-wrong)
- [About the project](#about-the-project)

## A look around

**Today.** kiv opens on what matters now: your last game, one habit to work on
and a short list of training.

![The Today screen with the last game, a habit and the day's training](docs/screenshots/today.png)

**Move by move.** See how good the move was, what was better, and what
happens next.

![The Analysis view with a move rating and the best move](docs/screenshots/desktop_analyze.png)

**What if?** Play your own move. kiv checks it and keeps your real game
unchanged.

![A tried move rated by kiv, listed separately from the game](docs/screenshots/desktop_whatif.png)

**Puzzle training.** A wrong move is shown clearly, then you try again.

![A puzzle with a wrong move marked in red](docs/screenshots/training_wrong.png)

**Your progress.** Three rounds of the same puzzles, with your results.

![The training overview with three cycles and a map of puzzles](docs/screenshots/training_dashboard.png)

**Library.** Pick a topic, read the idea, then solve it on the board.

![The list of lessons in the Library, with a preview](docs/screenshots/library.png)
![A lesson about forks next to a practice position](docs/screenshots/library_lesson.png)

**Custom collections.** Besides the 50, 100 and 200 puzzle sets kiv builds for
you, choose your own: how many puzzles, how hard, which themes.

**Insights.** Patterns across the games you have reviewed. Type your Lichess or
Chess.com name once and kiv downloads and reviews your recent games for you.
kiv looks for 13 habits, such as releasing tension early, pushing pawns in
front of your king or ignoring threats, and only names one when there is enough
evidence. A habit has a **Fix** button for a short drill on positions from your
games, and a recurring weakness has a **Train this** button that opens matching
puzzles. This example has only one game, so kiv says it needs more before
naming a weakness.

![The Insights page after one reviewed game](docs/screenshots/desktop_insights.png)

<sub>Screenshots are produced from kiv's own screens using sample games,
including Paul Morphy's famous 1858 game at the Paris Opera.</sub>

## What you can do

### Get your games in
- Load recent public games by **Chess.com or Lichess username**.
- Open a **PGN file** or paste PGN text (PGN is the standard file format for
  chess games).
- Set up any position from a **FEN** code, or play moves on an empty board.
- Save or copy a game as PGN, including the move ratings.
- Click a saved game in **Games** to open it in **Analyze**. If it has not been
  analysed yet, that starts by itself.

**Player database**, in Games, looks up any public player: their openings and results with
each colour, and every game to open and analyse.

![A player lookup: results per opening as White and Black, then the games](docs/screenshots/player_database.png)

For games from Chess.com or Lichess, kiv also shows both players' public
profile: title, name and current ratings, plus the profile picture on
Chess.com. Games from other sources show a plain silhouette.

### Analyse with Stockfish
- Press **Analyse game** to rate every move; the board follows along.
- **Learn from your mistakes:** go back to your mistakes and blunders and find
  the better move, like a puzzle.
- Read the **Report**: accuracy for both players, a count of each kind of
  move, a graph of how the game swung, key moments and learning points.
- Step through the **Analysis** view: the rating of each move, the best move
  and the line the engine expects.
- Turn on the **live engine** to see its thinking for any position, and
  press **T** to show the opponent's threat.
- Run a **deeper review** when you want more certainty.

### Train tactics
The **Woodpecker method** means solving one set of puzzles again and again so
that patterns become second nature.

- Choose 50, 100 or 200 puzzles; a short test finds your level first.
- Solve the set three times. kiv tracks accuracy, time and streaks.
- Use hints when stuck, or **give up** to see the solution, then analyse the
  puzzle on the board.
- When you play a wrong move, kiv shows on the board why it fails: the
  opponent's best reply slides in with an arrow and a short sentence names what
  you lose. Click the board, or press Esc or Space, to go back to your turn.
- Mistakes and blunders from games you analyse, one at a time or in bulk from
  Insights, become puzzles too, and come back at growing intervals until you
  get them right. **Today** asks for at most 12 a day, recent and costly ones
  first, however many are waiting.
- About 38,800 puzzles are included, at least 1,000 for every theme, and you
  can download more.

### Your new games, ready to review
kiv looks for games you have just finished on Chess.com or Lichess, analyzes
them quietly in the background and tells you when one is ready. On Windows it
keeps doing so from the tray, next to the clock, after you close the window.
Games still being played are never downloaded or shown.

### Know the board
Learn square names, colours and notation with a labelled board and short timed
drills.

![A board with every square named, beside a short guide to chess notation](docs/screenshots/board.png)

### Openings and endings
- **Opening trainer:** practise the openings from your own games and see where
  you went wrong. A move is only a mistake when it is outside the opening book
  and really cost you something. **Fix** plays the line up to it and has you
  find a better move, three times. It works offline from the games saved on
  your PC.
- **Repertoires:** import a Lichess study, a PGN with variations, or a YouTube
  video whose description links to a study, and drill every branch. The
  author's comments and arrows are shown, and positions come back when they are
  due. Everything is kept on your PC; only the import goes online.
- **Endgame drills:** play endings against Stockfish in six groups
  (Checkmates, Pawn, Rook, Minor piece, Queen and Imbalances), more than 100
  positions in all. You either win or hold the draw, and your progress is
  saved on this PC.

![The Lucena position, ready to be played against Stockfish](docs/screenshots/endgame.png)

### Study
- 38 lessons in **More → Library**, on six shelves, from forks and pins to
  smothered mate, zugzwang and under-promotion. Each has four positions to
  solve. **Train this idea** turns a lesson into a Woodpecker collection of
  puzzles with the same idea, at your level.
- **Open a PGN study** in Games and read it move by move with the author's
  notes.

### Track your habits
Games you analyse are kept in **Games** on your PC, where you can search them
and reopen them with their analysis, and **Insights** points out mistakes that
keep coming back. You can turn saving off in Games or in Settings; **Review my
games** and the Insights set-up turn it on again because they save the games
they review.

- **Habit drills:** a short drill on positions from your own games where a
  habit happened. A move passes if it is Stockfish's choice, or close to it and
  not the habit again. A right move gets a green tick and a chime; a wrong
  move is played out on the board so you see why. Rushed and
  time-trouble positions start with **Think first**: the pieces stay locked
  for 10 seconds while you look for candidate moves and the opponent's threat.
  Draw arrows and circles with the right mouse button meanwhile, and change
  the wait to 5 or 15 seconds, or turn it off, at the top of the drill.
- **Quick fix:** 12 puzzles for a habit, without touching your collection or
  rating.
- **Focus:** pin a habit and see how it changes over your next games.
- Prefer to work it out yourself? Turn off **Demonstrate why wrong moves fail**
  in Settings, and a **Why?** button shows it only when you ask.

### Make it yours
Light or dark theme, five board colours, the Cburnett pieces, and sounds for moves, captures,
check, mate and puzzles in five styles.

You can also add your own look in **Settings → Appearance**:

- **Import piece set:** a folder or `.zip` with twelve pictures named `wP`,
  `wN`, `wB`, `wR`, `wQ`, `wK` and `bP` to `bK`, as `.svg`, `.png` or `.webp`
  (up to 2 MB each).
- **Create theme**, or **Import board theme** from a `.json` file. The three
  highlight colours are optional:

  ```json
  {
    "name": "Sea",
    "lightSquare": "#DCE9F2",
    "darkSquare": "#4F7FA3",
    "lastMoveHighlight": "#FFD54F66",
    "selectedSquare": "#3366CC80",
    "checkHighlight": "#E53935"
  }
  ```

## Install kiv

**You need:** a 64-bit Windows 10 or 11 PC (tested on Windows 11) with about
150 MB of free space. Stockfish comes with kiv.

### ⬇️ [Download the latest version](https://github.com/Simpledog1/kiv-chess/releases/latest)

1. On that page, under **Assets**, download `kiv-Setup-….exe`.
2. Run it. It installs just for you and needs no administrator password.
3. Windows may say it does not recognise the app, because kiv is not signed
   with a paid certificate. Choose **More info → Run anyway** if you
   downloaded it from this project's page.
4. Open **kiv** from the Start menu.

Developers can also
[build kiv from source](docs/DEVELOPMENT.md#build-from-source).

To **update**, run the newer installer; your settings and history stay. This
also holds for Ply, as kiv was called before: kiv copies its data the first
time it starts and leaves the old folder as it was. To
**remove** kiv, use Windows Settings → Apps → Installed apps.

## Your first game

1. **Load games.** Open **Analyze**, pick Chess.com or Lichess,
   type a username and press **Load games**. Or use **Open PGN** /
   **Paste PGN** at the bottom. To have kiv review many games for you, type
   your username on **Today** instead.
2. **Click a game.** The board turns to your side.
3. **Press Analyse game.** The time depends on your PC and the length of the
   game. You can keep looking around while it works.
4. **Look at the Report**, then click a key moment to jump to it.
5. **Switch to Analysis** and step through with the arrow keys. Press `?` for
   every keyboard shortcut.
6. **Try something else:** drag a piece. **Back to game** returns you.
7. **Keep going:** open **Train** for puzzles or **More → Library** for
   lessons. **Settings**, the gear at the bottom left, holds sounds, board colours, your usernames, history and
   engine options.

| Key | What it does |
|---|---|
| ← → | Previous / next move |
| Home, End (or ↑ ↓) | First / last move |
| F | Flip the board |
| Space | Play through the game |
| E | Live engine on or off |
| T | Show the opponent's threat |
| Backspace / Esc | Take back a tried move / return to the game |

## Chess words in plain English

**Evaluation** is the engine's score. `+1.5` means White is ahead by about a
pawn and a half; a minus favours Black; `#3` means mate in three.

**Accuracy** is a score out of 100 for how well a side kept its winning
chances. Use it to compare your own games; other sites calculate it
differently.

**Best line** (or *principal variation*) is the sequence the engine expects if
both sides play well.

**Puzzle themes** name the trick in a position, such as a *fork* (one piece
attacks two) or a *pin* (a piece cannot move without losing something behind
it).

| Rating | Meaning |
|---|---|
| Brilliant | A strong move that also gives up material |
| Critical | The only move that holds the position |
| Best | The engine's first choice |
| Excellent / Good | Nearly as strong, or slightly weaker |
| Theory | A known opening move |
| Forced | The only legal move |
| Inaccuracy | A small slip |
| Mistake | A clear loss of winning chances |
| Blunder | A serious error |

Ratings depend on how deeply the engine looks, so they can differ a little
between runs and from other websites.

## Questions

**Is kiv free?** Yes. There are no purchases or subscriptions.

**Do I need a Chess.com or Lichess account?** No. A username is only used to
find public games, and you can skip it and open PGN files.

**Do I need to install Stockfish?** No, it is included.

**Does it work offline?** Analysis, PGN files, training, habit drills, endgame
drills, the Opening trainer (from your saved games) and lessons work without
internet. Loading games, new player profiles and downloading more puzzles need
it.

**Where are my games kept?** On your PC, in `%APPDATA%\Simpledog1\kiv` (paste
that into File Explorer's address bar). Games are kept unless you turn
history off. Settings, training progress, your saved blunders and cached player
profiles are kept either way. Settings → Profiles & privacy can delete history, cached player
pictures and training data.

**What does kiv send over the internet?** Usernames, to the official
Chess.com and Lichess services: the ones you type, and those of the two players
in a game from that site. While it watches for new games, it asks for yours
about once a minute. Importing a repertoire opens the study or video page you
pasted. kiv also tells those sites its name and this
project's address, as the sites ask apps to do. No passwords, no tracking.

**Is there a phone version?** Not one that is ready to use.

**Good to know:** standard chess only (no Chess960 or variants), public games
only, and side variations in imported games are not kept (study files show the
main line). Moves you try are not saved.

**Why is kiv still running after I close it?** It is watching for your finished
games. Right-click its icon next to the clock and choose **Quit**, or turn off
**Minimize to tray and watch for games** in Settings → Profiles & privacy.

## If something goes wrong

| Problem | What to try |
|---|---|
| kiv will not start, or `VCRUNTIME140.dll` / `MSVCP140.dll` is missing | Run the latest installer again; it includes the Visual C++ runtime |
| "Stockfish is missing from the kiv folder" | Your antivirus may have removed it: restore the file or reinstall |
| The engine seems stuck or slow | Settings → Engine → **Check engine**; lower the analysis depth or raise Threads |
| No player found | Check the spelling and that the right site is selected |
| The site is "rate-limiting requests" | Wait a minute and try again |
| No internet connection | Open a PGN file instead; analysis still works |
| A PGN will not open | It must be standard chess, under 20 MB (5 MB for Library studies) |
| No notification after a game | Windows hides notifications while an app is full screen or Do not disturb is on; the game is still in Games |
| No sound | Settings → Sound: check the switch, volume and categories, and your Windows volume |
| A player has no picture | They may not have one, or the game is not from Chess.com |

## About the project

- **Report a problem or suggest something:**
  [open an issue](https://github.com/Simpledog1/kiv-chess/issues). Say what
  you did, what happened, and your kiv version (Settings → About).
- **Source code:** this repository. To build it, see
  [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
- **What changed:** [CHANGELOG.md](CHANGELOG.md).
- **Creator:** kiv was created by [Simpledog1](https://github.com/Simpledog1).
- **License and credits:** see [License and credits](#license-and-credits).

Puzzles come from the [Lichess puzzle database](https://database.lichess.org/#puzzles).
kiv is an independent project, not affiliated with Chess.com, Lichess or the
Stockfish team.

## License and credits

Copyright (c) 2026 [Simpledog1](https://github.com/Simpledog1). kiv is free
software under the **GNU General Public License, version 3 or later**
([LICENSE](LICENSE), [NOTICE](NOTICE)).

- **If you use kiv:** you can use it, read the code, change it and share it,
  free of charge.
- **If you share kiv, changed or not:** keep the copyright notices and the
  license, say what you changed, license your version under the GPL too, and
  make its source code available. This applies to versions changed or
  rewritten with AI tools as well; the license does not go away because a tool
  made the changes. It does not cover a new program written from scratch.
- **Name and logo:** "kiv" and the bishop logo identify this project. The
  license does not let a changed version present itself as the original, so
  please rename and re-draw yours.
- **Earlier versions:** source published up to commit `d08e033` and releases up
  to 1.8.0 were offered under the MIT License. See [NOTICE](NOTICE).
- **Third-party parts:** Stockfish (GPL v3), dartchess (GPL v3), the Cburnett
  chess pieces (GPL v2 or later), Lichess opening and puzzle data (CC0), the
  Roboto font (Apache 2.0) and Flutter packages keep their own authors and
  licenses. Details and sources are in
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), and the full license
  texts are in the app under Settings → Licenses and credits.
