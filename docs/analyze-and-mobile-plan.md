# Ply: critique, lightweight version and mobile plan

Written 2026-12-20 from the code on `p0-training-foundations`, including the
uncommitted work. No feature has been removed.

**Decided 2026-12-27:** the full app (1.10) stays the product. The slimmed-down
version is kept on the branch `analyze-app`; its bigger puzzle pack, saved games
by default and returning mistakes were brought over. Phone work has not started.

## 1. Is the direction wrong?

Yes, if the goal is still "analyse my games".

| Part of `lib/` | Lines (approx.) |
|---|---|
| Analyze (screen, review, board, engine) | 8,400 |
| Training (puzzles, habits, openings, endgames) | 12,000 |
| Insights | 4,200 |
| Library | 2,800 |
| Board drills | 600 |
| Total, including shared code | 34,100 |

More than half of the app is not Analyze, and the next planned work moves further
away: the current branch is training and library groundwork, and the research
note's P1 is a lesson curriculum of about 45 lessons, rated a month or more.
Meanwhile Analyze still loses its results on close by default, drops PGN
variations, and needed the mistake drill fixed.

My advice: stop adding to Training and Library. Make the product one loop:
**open a game, review it, practise your own mistakes, see them again later.**

Be clear about the competition before spending money on phones: Lichess gives
analysis away free. Ply's reasons to exist are that it needs no account, runs the
engine on your own device, keeps your games private, and turns your mistakes into
puzzles.

## 2. Verdicts

KEEP: belongs in an Analyze app as it is. CHANGE: belongs, but needs work.
CUT: leave out of the Analyze app. CUT does not mean delete: the code stays in
the full build unless you say otherwise.

### Analyze

| Feature | Verdict | Reason from the code |
|---|---|---|
| Load from Chess.com / Lichess | KEEP | Public API, no account. Reopens saved analysis by game URL. |
| Full review: graph, accuracy, move classes, learning points | KEEP | The core. Fixed depth with two lines, so scores are comparable; a stopped review resumes. |
| Live engine, threat | KEEP | Clean one-engine design behind a small `EngineTransport` interface. |
| Learn from your mistakes | KEEP | Fixed, now on the habit drill screen. |
| Opening names | KEEP | Offline and small. Names only. |
| Player names, ratings, pictures | KEEP | Small and helpful. It sends both players' usernames to the site. |
| PGN / FEN import | CHANGE | Variations are discarded (`chess_game.dart:19`). Comments are kept only for clock times. |
| PGN export | CHANGE | Marks only inaccuracies, mistakes and blunders. No evaluations, no what-if moves, and re-importing loses the review. |
| Save to History, Revisit later | CHANGE | History is off by default (`settings.dart`), so a review is gone when Ply closes. "Revisit" is hidden until history is on. |
| Board arrows and circles | CHANGE | Right mouse button only (`chess_board.dart`). Nothing on touch. |
| Narrow (phone) layout | CHANGE | The load box stays on top after a game is loaded, and the review summary is at the bottom of one long scroll. |
| Player database | CUT | It is opponent scouting: downloads up to all of anyone's games with opening statistics. The load box already fetches a player's games. |

### Everything else

| Screen | Verdict | Reason |
|---|---|---|
| History | CHANGE | Keep as "Your games". Without it, saving is a dead end. It is empty by default. |
| Insights | CUT | 4,200 lines, and it says little until 5 reviewed games are saved. Keep one idea: "review my last N games" to fill the mistake queue. |
| Your blunders (practice queue) | CHANGE | The one training page that is really Analyze. It only fills when your username is set and a review finishes, mistake-drill answers do not count toward it, and it is buried under Training. |
| Habit drill | KEEP the screen, CUT the Insights entry | The screen now serves the mistake puzzles. |
| Puzzle training (Woodpecker) | CUT | Generic Lichess puzzles with their own setup, calibration and cycles. A good product, but a different one. |
| Opening trainer | CUT | A repertoire trainer. It uses your games but analyses nothing. |
| Endgame drills | CUT | Set positions against full-strength Stockfish. Unrelated to your games. |
| Library (38 lessons in the working tree) | CUT | Teaching text not tied to your games, with a permanent writing cost. |
| Board (square names, notation) | CUT | Beginner drills with no link to analysis. |
| Settings | CHANGE | Threads, hash and classification thresholds are expert dials, and review settings are split with the gear on Analyze. |
| Sounds | CHANGE | Keep move sounds. Five sound themes are more than Analyze needs. |
| Themes and board colours | KEEP | Cheap, and people care. |
| Navigation | CHANGE | Seven sections. Too many for a phone bar. |
| Licences page | CHANGE | Says Ply bundles the Android engine binary, even on Windows (`main.dart:128`). |
| Windows installer | KEEP | Works. |

### What Analyze is missing or does badly

1. Results are not kept unless history is turned on.
2. Only one what-if line. Branching somewhere else replaces it; there is no variation tree.
3. Imported variations and comments are lost.
4. Clock times are read from the PGN but Analyze never shows them, so you cannot see that a blunder came from time trouble.
5. Mistake-drill answers do not feed the practice queue.
6. With no username set, both players' mistakes become "your" puzzles, and none reach the queue.
7. A running review is not paused when the app goes to the background (only the live engine is). This matters on phones.
8. No opening statistics or endgame tablebase. I would not add either yet.

## 3. Plan

### 3.1 Structure: one codebase, two entry points

- `lib/main.dart` stays the full app. Add `lib/main_analyze.dart` with three
  sections: Analyze, Your games, Settings.
- Untangle first. Analyze's mistake drill imports the training controller and the
  endgame and puzzle modules (through `habit_drill.dart` and `remediation.dart`),
  and `Services` requires a `TrainingController`. Move the few shared types out
  and make training optional.
- Android and iOS: build flavors for app id, name, icon and assets.
- Windows: as far as I know Flutter has no Windows flavors, so a second Windows
  product would need its own exe name and installer id.

Rejected: a separate app or repository (every fix done twice), and splitting into
packages now (more refactoring than two entry points need).

### 3.2 Which platform gets which

| Platform | Full | Analyze |
|---|---|---|
| Windows | Yes, as today | Optional second installer |
| Android | No | Yes, first |
| iOS | No | Yes, after Android |

Phones get Analyze only: the training screens are the largest part of the app and
the least ready for touch.

### 3.3 "Lightweight" will not be much smaller

The Windows release folder is 137 MB, and `stockfish.exe` is 99 MB of it. All
assets are under 3 MB. Removing every other feature saves a few megabytes. A
really small app needs a smaller engine, which is weaker and will rate some moves
differently from the desktop. The Android size has not been measured: this PC has
no Android SDK.

### 3.4 Phone changes

**Layout.** Board at full width with a thinner evaluation bar. Hide the load box
once a game is open. Tabs under the board (Report, Moves, Engine) instead of one
scroll. Step buttons fixed at the bottom. In the drill, keep the answer buttons on
screen (on a 400x850 window they are below the fold today).

**Touch.** Tap and drag already work, and so do the step buttons. Add swipe or
hold-to-repeat for stepping, a touch way to draw arrows (or drop them on phones),
and reword keyboard hints such as "Press ← to step back".

**Storage.** The existing JSON files work on both systems. Turn history on by
default. Replace "saved on this PC" wording. Both stores need a privacy policy
page, because usernames are sent to Chess.com and Lichess.

**Engine, Android.** Today: the official Stockfish binary shipped as
`libstockfish.so` and run as a child process. That design is allowed, but has not
been checked on a device since the Windows work began. Lower the default thread
count, and pause reviews in the background.

**Engine, iOS.** Child processes are not allowed, so the current approach cannot
work. Stockfish must be compiled into the app. Lichess publishes
[multistockfish](https://pub.dev/packages/multistockfish) (GPL-3.0, Android and
iOS, Stockfish 19, runs on native threads). It offers a "light" build with a net
of about 1 MB, or a build without a net that you supply as a file. Ply's UCI code
only needs lines in and commands out, so this is a new `EngineTransport`, not a
rewrite. Try it on Android too: one engine path for both phones is better than
two. The cost: an engine crash takes the app down with it.

### 3.5 Licence and store problems

| Issue | Detail |
|---|---|
| GPL on the Apple App Store | The main risk. In 2010 the FSF held that App Store terms add restrictions the GPL forbids, and [Apple removed GNU Go](https://www.fsf.org/news/2010-05-app-store-compliance) rather than change them. The FSF says this [applies to all GPL versions](https://www.fsf.org/blogs/licensing/more-about-the-app-store-gpl-enforcement). Stockfish apps are on the store today, and Lichess's app is plain GPL-3.0 with no App Store exception, so it is tolerated in practice. But a Stockfish or dartchess copyright holder could ask for removal. |
| Can you fix that with an exception? | Only for your own code. Stockfish and dartchess are not yours. This is not legal advice; ask a lawyer if the risk matters. |
| GPL on Google Play | No comparable problem. Publish the tagged source for every release and keep the licence page. |
| Android signing | Release builds are signed with the debug key (`android/app/build.gradle.kts`). Play needs your own upload key. |
| 16 KB memory pages | From [February 1, 2027](https://developer.android.com/guide/practices/page-sizes) Play rejects updates with native code that does not support them. Check the Stockfish binary on the first Android build. |
| Target API | [API 36](https://developer.android.com/google/play/requirements/target-sdk) is required. Flutter 3.50.2 already defaults to it. |
| New personal Play accounts | A [closed test with 12 testers for 14 days](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) before release. |
| Apple | [$99 a year](https://developer.apple.com/programs/). Uploads must be built with [Xcode 26 and the iOS 26 SDK](https://developer.apple.com/news/upcoming-requirements/). |
| Name | Check that "Ply" is free on both stores. |

### 3.6 What you need on Windows

**Android:** Android Studio with the SDK and NDK, a Play Console account, your
own upload key, and a real arm64 phone (the bundled engine is arm64 only, so an
ordinary PC emulator will not run it). Build with `flutter build appbundle`.

**iOS:** Windows cannot build iOS apps. You need macOS with Xcode somewhere:

- A cloud build service such as Codemagic (it advertises free macOS minutes for
  individuals) or GitHub Actions macOS runners.
- The Apple Developer Program, an App Store Connect app record and an API key.
- A real iPhone, testing through TestFlight. There is no simulator on Windows.

Cloud builds are enough to ship, but painful for debugging a native engine. If iOS
matters, plan on getting a Mac.

### 3.7 Order of work

| Step | What | Size |
|---|---|---|
| 1 | Analyze fixes: keep results by default, mistake answers feed the queue, show clock times, phone-ready layout | Medium |
| 2 | Untangle, add `main_analyze.dart`, prove it as a Windows build | Medium |
| 3 | Android: engine on a real phone, signing, page-size check, closed test | Medium |
| 4 | iOS: first prove the engine on a Mac or CI, then TestFlight | Large, riskiest |

Variation trees and full PGN round-tripping are a later, separate piece of work.

## 4. Decisions needed

1. Does "lightweight" mean fewer features (my assumption) or a small download?
2. Should the Analyze app include Your games and the mistake queue? I say yes.
3. Should Windows also get an Analyze-only installer, or only the phones?
4. Is iOS worth the yearly fee, a Mac and the licence risk? I would ship Android
   first and decide afterwards.
5. Freeze Library and Training expansion once the current branch is committed? I
   say yes.

## Sources

- [multistockfish on pub.dev](https://pub.dev/packages/multistockfish)
- [FSF: App Store GPL enforcement](https://www.fsf.org/blogs/licensing/more-about-the-app-store-gpl-enforcement)
- [FSF: GNU Go removal](https://www.fsf.org/news/2010-05-app-store-compliance)
- [Lichess mobile licence file](https://raw.githubusercontent.com/lichess-org/mobile/main/LICENSE)
- [Apple upcoming requirements](https://developer.apple.com/news/upcoming-requirements/)
- [Apple Developer Program](https://developer.apple.com/programs/)
- [Play target API level](https://developer.android.com/google/play/requirements/target-sdk)
- [16 KB page sizes](https://developer.android.com/guide/practices/page-sizes)
- [Play testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)
- [Building iOS from Windows with Codemagic](https://codestax.medium.com/using-codemagic-to-ship-ios-apps-without-a-physical-mac-e11d39c4b3f8)

Not checked, from general knowledge: Windows flavor support, and GitHub Actions
macOS runners for this repository.
