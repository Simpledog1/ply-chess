# P0 Training Foundations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the training data defects, move lesson progress into its own store, link lessons to Woodpecker, add cycle time targets and a leech drill, and widen the starter pack, so the expanded Library (P1) has a sound base.

**Architecture:** Everything stays in Dart and JSON files with atomic writes. New logic goes in small pure functions (`criteriaForThemes`, `cycleTimeTarget`, `leeches`, `LeechRun`) that screens only display; one new store (`LearningStore`) holds lesson progress. The leech drill is a side run like Quick fix: it never touches cycles, the rating estimate or attempts.

**Tech Stack:** Flutter/Dart, `dartchess 0.14.0`, `flutter_test`, Node 22.15+ for the pack builder. No new dependencies.

**Spec:** `docs/research/lucas-chess-vs-ply-training-research.md`, section 10 "P0: fix and strengthen what exists" (P0.1 to P0.6), with the defects listed in section 2.6 and the leech and time-target designs in section 4.4.

## Global Constraints

- No new entries in `pubspec.yaml` dependencies.
- JSON stores write a temp file, then rename it into place; an unreadable file is renamed `*.corrupt-<millisecondsSinceEpoch>`, never overwritten; every store has `schemaVersion` and refuses a file from a newer version (pattern: `endgame_progress.dart`).
- Offline-first: nothing in these tasks may need the network at run time.
- Ids saved with progress (puzzle ids, lesson ids, drill ids) are never renamed or reused.
- Puzzle results are never presented as evidence about real games.
- UI copy is plain English in Ply's existing tone; no new screens, so desktop and the stacked narrow layout (under 860 px) both keep working.
- Commit messages carry no `Co-Authored-By` or other Claude/Anthropic attribution (user's global rule). Stage only the files each task names: the working tree already has unrelated changes to `pubspec.lock` and `windows/flutter/generated_plugin*`; do not stage those.
- Work on a branch `p0-training-foundations`, not on `main`.

## Review Focus

1. **Existing installs with lesson progress in `settings.json`:** progress must carry over once, never be lost, and a corrupt `learning.json` must not stop the app starting. Pinned in Task 2.
2. **"Train this idea" with no training profile, an uncalibrated profile, or an active collection:** a message and no crash, as Insights' "Train this" already does. Pinned in Task 3.
3. **A lesson theme with fewer puzzles in the player's rating window than the 50 asked for:** the existing shortage message appears; criteria never leave 400 to 3200 or go below size 10. Pinned in Task 3.
4. **Time target when cycle 1 had few or no solved puzzles, or very fast ones:** no target (not zero, not a crash); never below 5 s. Pinned in Task 4.
5. **Leech drill edge cases:** no leeches hides the card; leaving mid-drill keeps the clears already earned; the drill never adds an attempt or changes the estimate; a collection saved before this change (no `leechCleared` key) loads. Pinned in Tasks 5 and 6.

---

### Task 1: Fix theme data defects (P0.1)

**Files:**
- Modify: `lib/training/puzzle.dart`, `lib/training/weakness_themes.dart`
- Create: `test/theme_data_test.dart`

**Interfaces:**
- Produces: `const motifPriority` (renamed from the private `_motifPriority`, same type `List<String>`, `discoveredCheck` added directly after `discoveredAttack`); `Iterable<String> get weaknessTitles` in `weakness_themes.dart`. Task 7 reads `motifPriority`.

- [ ] **Step 1: Create the branch**

Run: `git switch -c p0-training-foundations`. Expected: `Switched to a new branch`.

- [ ] **Step 2: Write the failing tests** in `test/theme_data_test.dart` (pack parsed as in `test/training_test.dart`):

```dart
test('every theme a weakness maps to exists in the bundled pack', () {
  final seen = {for (final p in pack) ...p.themes};
  for (final title in weaknessTitles) {
    for (final t in themesForWeakness(title)) {
      expect(seen, contains(t), reason: '$title -> $t');
    }
  }
});
test('discovered check is a named motif', () {
  expect(themeName('discoveredCheck'), 'Discovered check');
  expect(primaryThemeOf(['middlegame', 'discoveredCheck', 'short']), 'discoveredCheck');
  expect(primaryThemeOf(['discoveredCheck', 'discoveredAttack']), 'discoveredAttack');
  expect(themesForWeakness('Tactics'), contains('discoveredCheck'));
});
```

- [ ] **Step 3: Run `flutter test test/theme_data_test.dart`.** Expected: both FAIL (`escape` not in the pack; `weaknessTitles` undefined).

- [ ] **Step 4: Implement.** In `puzzle.dart` rename `_motifPriority` to `motifPriority`, insert `'discoveredCheck'` after `'discoveredAttack'`, add `'discoveredCheck': 'Discovered check'` to `_themeNames`. In `weakness_themes.dart` remove `'escape'` from `'Defence'`, add `'discoveredCheck'` to `'Tactics'`, and add `Iterable<String> get weaknessTitles => _themesByWeakness.keys;`.

- [ ] **Step 5: Run `flutter test test/theme_data_test.dart test/weakness_themes_test.dart test/puzzle_test.dart` and `flutter analyze`.** Expected: all PASS, no analyzer issues.

- [ ] **Step 6: Update `docs/TRAINING.md`** line listing the Defence themes (remove `escape`, add `discoveredCheck` under Tactics). Commit:

```bash
git add lib/training/puzzle.dart lib/training/weakness_themes.dart test/theme_data_test.dart docs/TRAINING.md
git commit -m "fix(training): name discovered check and drop the unused escape theme"
```

---

### Task 2: LearningStore replaces `settings.libraryDone` (P0.2)

**Files:**
- Create: `lib/library/learning_store.dart`, `test/learning_store_test.dart`
- Modify: `lib/ui/services.dart`, `lib/main.dart`, `lib/ui/library/library_screen.dart`, `lib/ui/library/lesson_reader.dart`, `test/library_test.dart`, `docs/DEVELOPMENT.md` (file list)

**Interfaces:**
- Produces:
  - `class LearningStore extends ChangeNotifier { LearningStore([Directory? dir]); static const schemaVersion = 1; String? loadError; Set<String> get solvedIds; bool solved(String puzzleId); Future<void> load(); Future<void> markSolved(String puzzleId, {DateTime? at}); Future<void> importLegacy(Iterable<String> ids); }`
  - `Services.learning` (`final LearningStore learning`, constructor parameter `LearningStore? learning`, defaulting to an in-memory `LearningStore()` exactly like `endgames`).
- File format: `learning.json` = `{"version": 1, "solved": {"<puzzleId>": "<ISO time>"}}`. Mirror `lib/training/endgame_progress.dart` for the queue, atomic write, corrupt-file and newer-version handling. With no folder it lives in memory.
- `Settings.libraryDone` stays readable and is never cleared (older Ply versions keep working); nothing writes to it any more.

- [ ] **Step 1: Write the failing tests** in `test/learning_store_test.dart` (temp dir per test):
  - `markSolved` then a new `LearningStore(dir)..load()` has `solvedIds == {id}`.
  - `markSolved` of an id already present does not rewrite the file (file `lastModified` unchanged).
  - `importLegacy({'a','b'})` into an empty store gives `{'a','b'}`; calling it again changes nothing; ids already solved keep their original time.
  - A file containing `not json` is renamed to `learning.json.corrupt-<ms>`, `loadError` is non-null, `solvedIds` is empty, and `markSolved` afterwards works.
  - A file with `"version": 2` is refused the same way.
  - In-memory store (`LearningStore()`): `markSolved` works and touches no disk.

- [ ] **Step 2: Run `flutter test test/learning_store_test.dart`.** Expected: FAIL (file missing).

- [ ] **Step 3: Implement `LearningStore`** as specified above.

- [ ] **Step 4: Run the same command.** Expected: PASS.

- [ ] **Step 5: Wire it.** `main.dart`: create `LearningStore(dir)`, `await learning.load()`, `await learning.importLegacy(settings.libraryDone)`, pass to `Services`. `lesson_reader.dart` (the line that adds to `libraryDone` on `MoveVerdict.solved`) calls `Services.of(context).learning.markSolved(s.puzzle.id)`. `library_screen.dart` merges `s.learning` into its `Listenable.merge` and passes `s.learning.solvedIds` as `done`; `lesson_reader.dart` reads `done` from `learning.solvedIds`.

- [ ] **Step 6: Update `test/library_test.dart`.** The widget test that asserts `settings.libraryDone == {puzzle.id}` now builds `Services` with its own `LearningStore()` and asserts `learning.solvedIds == {puzzle.id}`. Add `test('a lesson solved before this version still counts')`: a `LearningStore` after `importLegacy({firstExampleId})` makes the card show `1 of 4 solved`.

- [ ] **Step 7: Run `flutter test test/library_test.dart test/learning_store_test.dart test/app_test.dart` and `flutter analyze`.** Expected: PASS.

- [ ] **Step 8: Commit.**

```bash
git add lib/library/learning_store.dart lib/ui/services.dart lib/main.dart lib/ui/library test/learning_store_test.dart test/library_test.dart docs/DEVELOPMENT.md
git commit -m "feat(library): keep lesson progress in its own learning store"
```

---

### Task 3: "Train this idea" from a lesson (P0.3)

**Files:**
- Modify: `lib/training/weakness_themes.dart`, `lib/ui/training/training_custom.dart`, `lib/ui/insights_cards.dart`, `lib/ui/library/lesson_reader.dart`
- Test: `test/weakness_themes_test.dart`, `test/library_test.dart`, existing `test/insights_setup_test.dart` ("Train this" group) must stay green

**Interfaces:**
- Produces:
  - `CustomCriteria criteriaForThemes(Set<String> themes, double estimate, {int size = 50})` in `weakness_themes.dart`: `minRating = round50(estimate - 200)`, `maxRating = round50(estimate + 100)`, both clamped to `CustomCriteria.lowestRating..highestRating`, `size` clamped to `minSize..maxSize`. `criteriaForWeakness` becomes a thin wrapper that returns null for an unknown title and otherwise calls it.
  - `void trainThemes(BuildContext context, CustomCriteria? Function(double estimate) criteriaFor, {String button = 'Train this'})` in `training_custom.dart`: the guard flow now inlined in `insights_cards.dart` `_train` (no profile or not calibrated: snackbar `Set up Puzzle Training first, then come back and press $button.` then `openTraining()`; active collection: the existing "Finish your current collection..." snackbar then `openTraining()`; else `openCustomCollection(context, initial: criteriaFor(prof.estimate), onCreated: s.openTraining)`; a null criteria does nothing).

- [ ] **Step 1: Write the failing tests.**
  - `weakness_themes_test.dart`: `criteriaForThemes({'fork'}, 1500)` has `size 50`, `minRating 1300`, `maxRating 1600`, `themes {'fork'}`; with estimate 450 `minRating == 400`; with estimate 3300 `maxRating == 3200`; `size: 5` gives 10 and `size: 5000` gives 1000; `criteriaForWeakness('Unknown', 1500)` is null; `criteriaForWeakness('Tactics', 1500)` equals the old values (same size, ratings, themes).
  - `library_test.dart` (widget tests, patterned on the "Train this" group in `insights_setup_test.dart`): in the open fork lesson, tapping `Train this idea` with no training profile shows the text `Set up Puzzle Training first, then come back and press Train this idea.`; with a calibrated profile and an active collection it shows `Finish your current collection in Training before starting another.`; with a calibrated profile and none active it opens the custom collection screen whose theme chips include `Fork` and whose size field reads `50`.

- [ ] **Step 2: Run both files.** Expected: FAIL.

- [ ] **Step 3: Implement** `criteriaForThemes`, `trainThemes`, switch `insights_cards.dart` `_train` to `trainThemes(context, (e) => criteriaForWeakness(w.title, e))`, and add a `FilledButton.tonal` labelled `Train this idea` (key `Key('lesson-train')`) at the end of the lesson page below the practice block in `lesson_reader.dart`, calling `trainThemes(context, (e) => criteriaForThemes({lesson.theme}, e), button: 'Train this idea')`. Add one line of help text above it: `Solve about 50 puzzles with this idea three times, at your level.`

- [ ] **Step 4: Run `flutter test test/weakness_themes_test.dart test/library_test.dart test/insights_setup_test.dart` and `flutter analyze`.** Expected: PASS (Insights behaviour unchanged).

- [ ] **Step 5: Update `docs/TRAINING.md`** ("Custom collections": a lesson's Train this idea uses the same criteria rule) and `README.md` Study section (one sentence). Commit:

```bash
git add lib/training/weakness_themes.dart lib/ui/training/training_custom.dart lib/ui/insights_cards.dart lib/ui/library/lesson_reader.dart test/weakness_themes_test.dart test/library_test.dart docs/TRAINING.md README.md
git commit -m "feat(library): let a lesson start a Woodpecker collection for its idea"
```

---

### Task 4: Cycle time targets (P0.4)

**Files:**
- Modify: `lib/training/recommender.dart` (config), `lib/training/training_stats.dart`, `lib/ui/training/training_screen.dart` (dashboard card), `lib/ui/training/training_results.dart` (cycle results)
- Create: `test/cycle_target_test.dart`

**Interfaces:**
- Produces:
  - `RecommenderConfig` gains `final List<double> cycleTimeFactors` (default `[1.0, 0.6, 0.4]`), `final int minTargetSeconds` (default `5`), `final int minTargetAttempts` (default `5`).
  - `Duration? cycleTimeTarget(TrainingCollection c, int cycleNumber, {RecommenderConfig config = const RecommenderConfig()})`: null for cycle 1; otherwise `median solved time of cycle 1 x factor[cycleNumber - 1]` (last factor for higher numbers), rounded to whole seconds, never below `minTargetSeconds`; null when cycle 1 is missing or has fewer than `minTargetAttempts` solved attempts.
  - `int onTargetCount(Iterable<Attempt> attempts, Duration target)`: attempts that are `firstTryCorrect` with `elapsedMs <= target.inMilliseconds`.
  - `String? cycleTargetSummary(TrainingCollection c, TrainingCycle cycle, {RecommenderConfig config = const RecommenderConfig()})`: null when there is no target; `Aim for 12 s or less per puzzle.` when the cycle has no attempts yet; else `Aim for 12 s or less per puzzle: 3 of 10 on target.` (the second number is the cycle's attempts so far).

- [ ] **Step 1: Write the failing tests** in `test/cycle_target_test.dart`, building a `TrainingCollection` of 10 puzzles from the pack with a completed cycle 1 of ten 20 000 ms first-try attempts (helper `attempt` from `test/training_test.dart`):
  - Targets: cycle 1 null, cycle 2 `Duration(seconds: 12)`, cycle 3 `Duration(seconds: 8)`.
  - Cycle 1 with four solved attempts (rest skipped): cycle 2 target null. Cycle 1 with no attempts: null.
  - Cycle 1 median 6 s: cycle 3 target `Duration(seconds: 5)`.
  - `onTargetCount` over attempts `[first-try 10 s, first-try 12 s, first-try 13 s, solved-with-help 5 s]` and target 12 s is `2`.
  - `cycleTargetSummary` strings exactly as above for 0 and for 10 attempts with 3 on target.

- [ ] **Step 2: Run `flutter test test/cycle_target_test.dart`.** Expected: FAIL.

- [ ] **Step 3: Implement** the three functions in `training_stats.dart` and the config fields.

- [ ] **Step 4: Run the same command.** Expected: PASS.

- [ ] **Step 5: Show it.** In the dashboard progress card (`_Dashboard` in `training_screen.dart`) add a muted `Text` under the "Cycle n of m" line showing `cycleTargetSummary(c, cycle)` when non-null; in `_CycleResults` add the same line for the finished cycle above `_SummaryStats`. The target is information only: nothing is blocked or scored differently.

- [ ] **Step 6: Run `flutter test test/cycle_target_test.dart test/training_test.dart test/training_ui_test.dart` and `flutter analyze`.** Expected: PASS.

- [ ] **Step 7: Update `docs/TRAINING.md`** (new "Time targets" paragraph under Recommendations: factors, floor, information only) and `CHANGELOG.md` under Unreleased/Added. Commit:

```bash
git add lib/training/recommender.dart lib/training/training_stats.dart lib/ui/training/training_screen.dart lib/ui/training/training_results.dart test/cycle_target_test.dart docs/TRAINING.md CHANGELOG.md
git commit -m "feat(training): show a time target for cycles two and three"
```

---

### Task 5: Leech rules (P0.5, logic only)

**Files:**
- Create: `lib/training/leech.dart`, `test/leech_test.dart`
- Modify: `lib/training/training_store.dart`

**Interfaces:**
- Produces:
  - `List<Puzzle> leeches(TrainingCollection c)`: puzzles, in collection membership order, with at least 2 attempts across `c.cycles` where `firstTryCorrect` is false, and whose id is not in `c.meta['leechCleared']` (a `List` of ids; absent means none cleared).
  - `class LeechRun { LeechRun(List<Puzzle> puzzles, {int gap = 3, int clean = 2}); Puzzle? get current; List<String> get queue; Set<String> get cleared; int get total; bool get done; void record(bool firstTry); }`. `record(true)` adds 1 to the current puzzle's clean streak; at `clean` the puzzle is cleared and leaves the queue, otherwise it is re-inserted after `gap` other puzzles (at the end if fewer remain). `record(false)` resets its streak and re-inserts it the same way. `queue` lists puzzle ids, current first. `total` is the number of puzzles the run started with.
  - `Future<void> TrainingStore.markLeechCleared(TrainingCollection c, Iterable<String> ids)`: adds the ids to `c.meta['leechCleared']` (no duplicates), notifies, saves.

- [ ] **Step 1: Write the failing tests** in `test/leech_test.dart`:
  - `leeches`: a puzzle missed in cycles 1 and 2 is a leech; missed only in cycle 1 is not; missed twice but listed in `meta['leechCleared']` is not; result order follows `c.puzzles`; a collection with no `leechCleared` key works.
  - `LeechRun` with puzzles `a..e`: `queue == [a,b,c,d,e]`; after `record(false)` the queue is `[b,c,d,a,e]`.
  - One-puzzle run `[a]`: `record(true)` leaves `a` current and not done; a second `record(true)` gives `done == true` and `cleared == {a}`.
  - `record(true)` then `record(false)` on the same puzzle resets its streak (it needs two further clean solves).
  - `markLeechCleared` survives `TrainingStore(dir)..load()`, and a second call with the same id does not duplicate it.

- [ ] **Step 2: Run `flutter test test/leech_test.dart`.** Expected: FAIL.

- [ ] **Step 3: Implement** `leech.dart` and `markLeechCleared` (use the store's existing `_save()` queue).

- [ ] **Step 4: Run the same command plus `flutter test test/training_test.dart`.** Expected: PASS (stored files without `leechCleared` still load).

- [ ] **Step 5: Commit.**

```bash
git add lib/training/leech.dart lib/training/training_store.dart test/leech_test.dart
git commit -m "feat(training): find leech puzzles and track clean solves"
```

---

### Task 6: Leech drill in the controller and results (P0.5, UI)

**Files:**
- Modify: `lib/training/training_controller.dart`, `lib/ui/training/training_solve.dart`, `lib/ui/training/training_results.dart`
- Test: `test/leech_test.dart` (controller group), `test/training_ui_test.dart` (card)

**Interfaces:**
- Consumes: `leeches`, `LeechRun`, `TrainingStore.markLeechCleared` (Task 5).
- Produces: `SessionKind.leech` (new enum value); `bool TrainingController.startLeechRun(TrainingCollection c)` (false when `leeches(c)` is empty; otherwise opens the first puzzle as `SessionKind.leech`); `bool nextLeech()` (opens the next queued puzzle, false when the run is done); `int get leechRemaining` (puzzles left to clear, 0 when no run).

- [ ] **Step 1: Write the failing controller tests** (set-up as in `test/quick_fix_test.dart`; seed the leeches by saving a completed 2-cycle collection through `store.addCollection` with hand-made attempts):
  - `startLeechRun` returns false for a collection with no leeches, and `session` stays null.
  - With leech puzzle `L`: `startLeechRun(c)` is true and `session!.kind == SessionKind.leech`; solving `L` first try twice (the `solve` helper from `training_test.dart`, moving on with `nextLeech`) makes `leechRemaining == 0`, `nextLeech()` false, and `c.meta['leechCleared']` contains `L.id`, also after reloading the store from disk.
  - The drill never changes anything else: `c.cycles` attempt counts, `profile.estimate` and `profile.deviation` are identical before and after, even when `L` is failed.
  - Closing the session after one clean solve keeps nothing cleared (a clear needs two) and leaves `meta['leechCleared']` absent.

- [ ] **Step 2: Run `flutter test test/leech_test.dart`.** Expected: FAIL.

- [ ] **Step 3: Implement in the controller.** Hold a private `LeechRun? _leech` and its collection. `_open` for `SessionKind.leech` uses `number = cleared + 1` and `total = run.total`. In `_record`, a `SessionKind.leech` branch runs first and synchronously calls `_leech!.record(a.firstTryCorrect)`, then awaits `store.markLeechCleared` only when that call newly cleared a puzzle; it returns without touching the store's attempts or the profile (same rule as `quickFix`).

- [ ] **Step 4: Run the controller tests.** Expected: PASS.

- [ ] **Step 5: Screens.** `training_solve.dart`: the header title for `leech` is `Leech drill`; the next-button label is `Next puzzle` while `t.leechRemaining > 0`, else `Done`; its handler calls `t.nextLeech()` and closes the session when it returns false. `training_screen.dart`'s page routing already shows the solve view for any non-blunder kind. In `training_results.dart` add a card to `_CycleResults` and `_CollectionResults`, shown only when `leeches(c)` is non-empty: title `n == 1 ? '1 puzzle keeps slipping' : '$n puzzles keep slipping'`, body `You missed these in two cycles. Solve each one cleanly twice, in a short drill that does not change your cycles or rating.`, a `FilledButton` `Drill them` calling `t.startLeechRun(c)`.

- [ ] **Step 6: Write and run the widget test** in `test/training_ui_test.dart` (use its set-up for a saved store): with a store holding a collection after cycle 2 with one leech, `_CycleResults` shows `1 puzzle keeps slipping` (title rule: `n == 1 ? '1 puzzle keeps slipping' : '$n puzzles keep slipping'`; use that rule in Step 5 too), tapping `Drill them` shows `Leech drill`; with no leeches neither `keeps slipping` nor `keep slipping` appears.

- [ ] **Step 7: Run `flutter test test/leech_test.dart test/training_ui_test.dart test/quick_fix_test.dart test/training_test.dart` and `flutter analyze`.** Expected: PASS.

- [ ] **Step 8: Update `docs/TRAINING.md`** (new "Leeches" section: rule, drill, side-run guarantee) and `CHANGELOG.md`. Commit:

```bash
git add lib/training/training_controller.dart lib/ui/training/training_solve.dart lib/ui/training/training_results.dart test/leech_test.dart test/training_ui_test.dart docs/TRAINING.md CHANGELOG.md
git commit -m "feat(training): add a leech drill for puzzles missed in two cycles"
```

---

### Task 7: Theme-complete starter pack and pinned lesson examples (P0.6)

**Gate:** needs the Lichess export (about 310 MB, `https://database.lichess.org/lichess_db_puzzle.csv.zst`, CC0). Ask the user to approve the download, or to place the file themselves, before Step 5. Steps 1 to 4 need no download and can be done and committed first.

**Files:**
- Modify: `lib/library/lessons.dart`, `tool/build_puzzle_pack.js`, `THIRD_PARTY_NOTICES.md`, `docs/TRAINING.md`
- Create: `test/pack_coverage_test.dart`, `test/fixtures/lesson_examples.json`
- Modify later (Step 6): `assets/puzzles/lichess_starter.csv`
- Test: `test/library_test.dart`

**Interfaces:**
- Consumes: `motifPriority` (Task 1).
- Produces: `LibraryLesson.pinned` (`final List<String> pinned`, default `const []`): puzzle ids shown first and in this order; `_pick` fills any remaining slots from the catalogue as today. `node tool/build_puzzle_pack.js <zst> <out> --extend <existing_pack.csv>`: keeps every row of the existing pack unchanged and first, then adds top-up rows.

- [ ] **Step 1: Record and pin the current examples.** Add a throwaway test that prints `libraryExamples(pack)` ids per lesson, run it once, delete it, then write the result to `test/fixtures/lesson_examples.json` (`{"fork": ["lichess:..", ...], ...}`) and set each lesson's `pinned` to the same ids in `lessons.dart`.

- [ ] **Step 2: Write the failing tests.**
  - `test/library_test.dart`: `libraryExamples(pack)` ids equal `lesson_examples.json` for every lesson, and still equal when `pack` has extra high-popularity puzzles of the same theme and rating window added (build them by copying a lesson's puzzle with new ids and `popularity: 100`).
  - `test/pack_coverage_test.dart`: reads `tool/build_puzzle_pack.js`, extracts the `MOTIF_PRIORITY` array literal with a regex and asserts it equals `motifPriority` (`expect(js, motifPriority)`); and asserts the bundled pack holds at least 150 puzzles for each key in `[fork, pin, skewer, discoveredAttack, discoveredCheck, doubleCheck, deflection, attraction, clearance, interference, intermezzo, xRayAttack, capturingDefender, trappedPiece, hangingPiece, sacrifice, quietMove, defensiveMove, zugzwang, backRankMate, smotheredMate, anastasiaMate, arabianMate, bodenMate, operaMate, pillsburysMate, morphysMate, equality]`, at least 100 for `[promotion, enPassant, castling, advancedPawn, exposedKing]`, and at least 20 for `underPromotion`.

- [ ] **Step 3: Run both files.** Expected: the "extra popular puzzles" case in `library_test.dart` FAILS until `_pick` honours `pinned` (Step 4); the coverage test FAILS (no `MOTIF_PRIORITY` in the JS; counts too low).

- [ ] **Step 4: Implement `pinned` in `_pick`** and the builder change in `tool/build_puzzle_pack.js`: add `MOTIF_PRIORITY` (copy of `motifPriority`, with a comment pointing to `lib/training/puzzle.dart`) and use it to choose each puzzle's primary motif instead of the first listed theme; add `--extend`; add a top-up pass that, per key in the list above, keeps a reservoir of at most 12 puzzles per rating band that pass the existing quality filters and are not already in the pack, until the key reaches its minimum or 4,500 rows have been added in total. Print per-theme counts of the extended pack. Run `flutter test test/library_test.dart` (pin test PASSES; coverage test still fails until Step 6).

- [ ] **Step 5: Rebuild the pack** (after the user's approval): `node tool/build_puzzle_pack.js lichess_db_puzzle.csv.zst assets/puzzles/lichess_starter.csv --extend assets/puzzles/lichess_starter.csv` after copying the current pack to a temp file used as the `--extend` input. If a key cannot reach its minimum under the filters, relax the rating-deviation and play-count filters for that key only and note it in `docs/TRAINING.md`.

- [ ] **Step 6: Verify.** Run `flutter test` (whole suite) and `flutter analyze`. Expected: PASS, including `test/puzzle_test.dart` (every bundled puzzle validates) and the pin and coverage tests; every previous puzzle id is still present. Check that once with `git show HEAD:assets/puzzles/lichess_starter.csv` (ids in column 1) against the new file and state the result in the commit message; it is not a permanent test.

- [ ] **Step 7: Update `THIRD_PARTY_NOTICES.md`** (export date and SHA-256 of the new `.zst`, pack size) and `docs/TRAINING.md` (pack size, theme minimums, `--extend`). Commit:

```bash
git add lib/library/lessons.dart tool/build_puzzle_pack.js assets/puzzles/lichess_starter.csv test/pack_coverage_test.dart test/fixtures/lesson_examples.json test/library_test.dart THIRD_PARTY_NOTICES.md docs/TRAINING.md
git commit -m "feat(training): widen the starter pack by theme and pin lesson examples"
```

---

## Self-review notes

- **Spec coverage:** P0.1 Task 1 (plus the builder's primary-theme mismatch, resolved in Task 7 through the shared `motifPriority` and its drift test); P0.2 Task 2; P0.3 Task 3; P0.4 Task 4; P0.5 Tasks 5 and 6; P0.6 Task 7 (the tag index from the roadmap row is deliberately left to P1, since nothing in P0 reads it; the pack widening is what P1's per-motif ladders need first).
- **Open decisions for the reviewer:** (a) the 310 MB download in Task 7; (b) `Settings.libraryDone` is kept and never cleared, so a downgrade keeps progress, at the cost of one dead field; (c) time targets are information only, not enforced.
- **Order:** Tasks 1 to 6 are independent of Task 7's download; Task 3 needs Task 1 only for the shared theme lists, Task 6 needs Task 5, Task 7 needs Task 1.
