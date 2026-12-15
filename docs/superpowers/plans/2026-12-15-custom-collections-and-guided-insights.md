# Custom Collections and Guided Insights Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let players build their own puzzle collection, review their downloaded games in bulk so Insights fills itself, and jump from an Insights weakness straight into a matching custom collection.

**Architecture:** A pure `custom_collection.dart` filters the puzzle catalogue by size, rating range, themes and reuse, and returns the existing `CollectionPlan` / `Shortage`, so saving and the three cycles are untouched. A `BulkReviewer` downloads a profile's games, runs the existing `runReview` over each in the background and saves them to `GameStore`, which Insights already reads. The Insights empty state becomes a three-step set-up card driven by `BulkReviewer`, and each recurring weakness gets a "Train this" button that opens the custom builder pre-filled.

**Tech Stack:** Flutter/Dart, `dartchess`, existing `GameFeed`, `runReview`, `GameStore`, `Settings.profiles`, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-15-custom-collections-and-guided-insights-design.md`

## Global Constraints

- Offline after download; data in JSON files in the data folder, written atomically (use existing stores only).
- Never build a collection smaller than asked: return `Shortage` instead (existing rule).
- Do not change automatic collection building (`buildCollection`, `planCollection` behaviour stays identical).
- Do not present puzzle results as evidence of weaknesses in real games.
- Public games only; no login. Downloads use the existing `GameFeed` (Ply user agent already set).
- Background review must stay responsive, show progress and have Stop.
- Windows desktop first; Android layouts must still build (`flutter analyze` clean).
- Follow existing style: private widgets as `part of 'training_screen.dart'` files; tests beside existing ones in `test/`.
- Commit messages: conventional style (`feat(training): ...`), no Claude/Anthropic attribution.

## Review Focus

- Custom collection with no themes selected: means "any theme", not zero puzzles.
- Min rating greater than max rating, or size 0 or absurdly large (e.g. 5000): the builder is blocked with a clear message, no crash.
- A theme selection that matches fewer puzzles than the size: a `Shortage` with the real count, never a short collection.
- Bulk review of a profile with fewer games than requested, or zero games, or an unknown user: finishes with a clear message, no stuck progress bar.
- Stopping or closing the app mid-review: games reviewed so far are kept; a game half-reviewed is not stored as complete.
- Pressing Update when everything is already reviewed: says "Up to date" and does not re-download reviews.
- Engine busy because the Analyse screen is reviewing a game: bulk review waits or refuses with a message rather than corrupting either.

---

### Task 1: Custom collection builder (pure logic)

**Files:**
- Create: `lib/training/custom_collection.dart`
- Test: `test/custom_collection_test.dart`

**Interfaces:**
- Consumes: `Puzzle` (`rating`, `themes`, `id`, `primaryTheme`), `CollectionPlan`, `Shortage` from `recommender.dart`.
- Produces:
  - `class CustomCriteria { const CustomCriteria({required this.size, required this.minRating, required this.maxRating, this.themes = const {}, this.allowReuse = false}); final int size, minRating, maxRating; final Set<String> themes; final bool allowReuse; String? get problem; }` — `problem` is a user-facing message or null (size outside 10–1000, min > max, ratings outside 400–3200).
  - `List<Puzzle> matchingPuzzles(Iterable<Puzzle> catalogue, CustomCriteria c, Set<String> used)`: puzzles in range, having at least one selected theme (any theme when empty), excluding `used` unless `allowReuse`.
  - `Object buildCustomCollection({required Iterable<Puzzle> catalogue, required CustomCriteria criteria, Set<String> used = const {}, int seed = 1})`: returns `CollectionPlan` (`center` = middle of the range, `halfWidth` = half the range, `targetThemes` = selected themes, `general`/`targeted` counts) or `Shortage`; spreads themes with the same 12% main-theme cap as `buildCollection` when no themes are selected.

- [ ] **Step 1: Write failing tests** in `test/custom_collection_test.dart` using small hand-made `Puzzle` lists:
  - `empty themes means any theme`: 20 puzzles in range, size 10 → `CollectionPlan` with 10 puzzles.
  - `themes filter`: only puzzles tagged `fork` are returned when `themes: {'fork'}`; `targetThemes == ['fork']`.
  - `rating range is inclusive`: puzzles at exactly min and max are included, min-1 and max+1 are not.
  - `reuse excluded by default`: ids in `used` are skipped; `allowReuse: true` includes them and sets `reusesOldPuzzles`.
  - `shortage reports real counts`: 6 matching, size 10 → `Shortage(wanted: 10, available: 6)`, `availableWithReuse` counts used ones too.
  - `problem`: size 5, size 5000, min 1500 > max 1200 each give a non-null `problem`; a valid one gives null.
  - `same seed same result`, different seed different order.
- [ ] **Step 2: Run** `flutter test test/custom_collection_test.dart` — Expected: FAIL (file/symbols missing).
- [ ] **Step 3: Implement** `custom_collection.dart` as specified; reuse `Shortage` and `CollectionPlan` unchanged; shuffle with `math.Random(seed)`.
- [ ] **Step 4: Run** the same command — Expected: all PASS. Also run `flutter test test/training_test.dart` — still PASS.
- [ ] **Step 5: Commit** `git add lib/training/custom_collection.dart test/custom_collection_test.dart && git commit -m "feat(training): build a collection from your own criteria"`

### Task 2: Controller support for custom collections

**Files:**
- Modify: `lib/training/training_controller.dart` (near `planCollection`, line ~229), `lib/training/recommender.dart` only if `toMeta` needs a `kind` field (prefer passing `reason`).
- Test: `test/training_test.dart`

**Interfaces:**
- Consumes: `buildCustomCollection`, `CustomCriteria` (Task 1).
- Produces:
  - `Object TrainingController.planCustom(CustomCriteria c, {int? seed})` → `CollectionPlan | Shortage`, excluding `store.usedPuzzleIds` unless `c.allowReuse`.
  - `int TrainingController.countMatching(CustomCriteria c)` → number of matching puzzles for the live preview.
  - `createCollection(plan)` unchanged; the saved collection's `meta['reason']` for custom plans is `'Custom collection'` (pass via an optional named parameter `String? reason` added to `createCollection`, default keeps `nextAdjustment.reason`).

- [ ] **Step 1: Write failing tests** in `test/training_test.dart` (use the existing helpers there): `planCustom returns a plan of the exact size`, `countMatching equals matchingPuzzles length`, `created custom collection keeps its reason and runs cycle 1` (after `createCollection(plan, reason: 'Custom collection')`, `store.active!.meta['reason'] == 'Custom collection'` and `active!.cycles.length == 1`).
- [ ] **Step 2: Run** `flutter test test/training_test.dart -p vm --plain-name "custom"` — Expected: FAIL.
- [ ] **Step 3: Implement** `planCustom`, `countMatching`, and the `reason` parameter on `createCollection`.
- [ ] **Step 4: Run** `flutter test test/training_test.dart` — Expected: PASS (existing tests unchanged).
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(training): plan and create custom collections"`

### Task 3: Custom collection screen

**Files:**
- Create: `lib/ui/training/training_custom.dart` (`part of 'training_screen.dart'`)
- Modify: `lib/ui/training/training_screen.dart` (add the `part` line; add a "Custom collection" button in `_NewCollectionState.build` next to the size picker; allow `_Setup` first-run flow to reach it after set-up is not needed)
- Test: `test/training_ui_test.dart`

**Interfaces:**
- Consumes: `TrainingController.planCustom`, `countMatching`, `createCollection(plan, reason:)`, `CustomCriteria`, `themeName`, `_Card`, `_Note`, `_PlanPreview`, `showPuzzleDownloads`.
- Produces: `class _CustomCollection extends StatefulWidget` with constructor `({required VoidCallback onCreated, CustomCriteria? initial})`, and a top-level `Future<void> openCustomCollection(BuildContext, {CustomCriteria? initial})` (used by Task 7).

Behaviour: size field (number, default `prof.preferredSize`), rating range as two number fields defaulting to `estimate−200 … estimate+100` rounded to 50, theme chips from the themes present in the catalogue (selected = filter; none selected = "any"), "Allow puzzles from earlier collections" switch, live line "N puzzles match" and `criteria.problem` shown in red with the button disabled. On a `Shortage` show the existing `_Note` with Download / Allow reuse / smaller-size actions. Create button "Create collection and start cycle 1" mirrors the automatic flow (`createCollection`, `onCreated`, `nextInCycle`).

- [ ] **Step 1: Write failing widget test** in `test/training_ui_test.dart` reusing its set-up: `custom collection: pick themes, see match count, create and start` — open Training, tap "Custom collection", enter size 20, tap the `Fork` chip, expect text matching `RegExp(r'\d+ puzzles match')`, tap "Create collection and start cycle 1", expect `training.active!.puzzles.length == 20` and every puzzle has theme `fork`. Add `custom collection: invalid range blocks create` (min 2000, max 1000 → create button disabled, message visible) and `custom collection: shortage offers download` (size 1000 with a rare theme → "Not enough suitable puzzles").
- [ ] **Step 2: Run** `flutter test test/training_ui_test.dart --plain-name "custom collection"` — Expected: FAIL.
- [ ] **Step 3: Implement** the screen and the entry button as described.
- [ ] **Step 4: Run** `flutter test test/training_ui_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(training): custom collection screen"`

### Task 4: Bulk game reviewer (engine queue)

**Files:**
- Create: `lib/analysis/bulk_review.dart`
- Test: `test/bulk_review_test.dart`

**Interfaces:**
- Consumes: `PlayerDatabase.download(site, username, limit)` / `PlayerDatabase.games` (`PlayerGame.pgn`), `GameStore` (`games`, `addAll`, `upsert`), `SavedGame` (`profile`, `myColor`, `review`, `copyWith`), `profileKey`, `runReview`, `ChessGame.fromPgn`, `newId`, `UciEngine` via a `Future<UciEngine> Function()` (`EngineService.engine`).
- Produces:
  - `enum BulkPhase { idle, downloading, reviewing, done, stopped, failed }`
  - `class BulkReviewer extends ChangeNotifier { BulkReviewer({required GameStore store, required Future<UciEngine> Function() engine, required int depth, HttpGet? get}); BulkPhase phase; int total; int reviewed; String? message; bool get running; Future<void> start(ChessSite site, String username, int games); Future<void> update(ChessSite site, String username, int games); void stop(); }`
  - `start`: downloads up to `games` games, stores each not already in the store (matched by identical `pgn` for the same profile key) as a `SavedGame(profile: key, myColor: detected from username)`, then reviews every game of that profile that lacks a complete review, newest first, saving each result with `store.upsert(game.copyWith(review: result))` only when `result.complete`. `update` = same (it skips games already complete and says "Up to date" when none needed). `stop` cancels the running search and keeps completed games. If no games come back, `phase = failed` with `message` ("No games found for <name>") or the feed's `OnlineException` message.

- [ ] **Step 1: Write failing tests** with a fake `HttpGet` returning two small PGNs (copy a fixture from `test/fixtures`) and a fake engine (follow `test/online_feed_test.dart` and `test/review_test.dart` patterns): `downloads, saves and reviews every game`, `skips games that are already reviewed`, `stop keeps finished games and stores no incomplete review`, `no games found fails with a message`, `second run with nothing new says up to date`, `a throwing feed ends failed, not stuck`.
- [ ] **Step 2: Run** `flutter test test/bulk_review_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `BulkReviewer`. Use `Insights.compute` unchanged afterwards (it reads `store.games`). Review one game at a time with `runReview(engine:, game:, depth:, isCancelled:)`; `notifyListeners` after each game.
- [ ] **Step 4: Run** `flutter test test/bulk_review_test.dart test/insights_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(insights): review downloaded games in the background"`

### Task 5: Wire the reviewer into the app and the player database

**Files:**
- Modify: `lib/ui/services.dart` (add `final BulkReviewer bulk`), `lib/main.dart` (construct it with `engine.engine`, `settings.reviewDepth`; dispose it), every `Services(` construction in `test/` (pass a reviewer or make the field nullable like `sound` — choose nullable `BulkReviewer? bulk` to avoid touching old tests), `lib/ui/player_database_screen.dart` (button), `lib/ui/analysis_controller.dart` (expose `reviewing`, already public).
- Test: `test/player_database_test.dart`

**Interfaces:**
- Consumes: `BulkReviewer` (Task 4).
- Produces: `Services.bulk` and a "Review my games" `FilledButton` on the player database report that calls `bulk.start(site, name, n)` for n from a small menu (25 / 50 / 100 / 200) and then shows a progress line with Stop. It is disabled with the text "Finish the review on the Analyse screen first" while `s.analysis.reviewing`; `BulkReviewer.start` also refuses (message, `phase: failed`) in that case via an `bool Function() busy` constructor argument added to Task 4's class.

- [ ] **Step 1: Write failing widget test** in `test/player_database_test.dart`: with a fake reviewer, tapping "Review my games" then "50" calls `start(site, name, 50)`; button disabled when analysis is reviewing.
- [ ] **Step 2: Run** `flutter test test/player_database_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** the wiring and the button; add `busy` to `BulkReviewer` (and update Task 4 tests to pass `busy: () => false`).
- [ ] **Step 4: Run** `flutter test test/player_database_test.dart test/bulk_review_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(insights): review my games from the player database"`

### Task 6: Guided Insights set-up card

**Files:**
- Create: `lib/ui/insights_setup.dart`
- Modify: `lib/ui/insights_screen.dart` (show the card when `reviewedGames < minGamesForInsights`, and an "Update" row above the report otherwise; show which account Insights is based on)
- Test: `test/insights_setup_test.dart`

**Interfaces:**
- Consumes: `Services.bulk`, `Settings.profiles`, `Settings.currentProfile`, `Settings.useProfile(site, username)`, `Insights.reviewedGames`, `minGamesForInsights`.
- Produces: `class InsightsSetupCard extends StatefulWidget` (no params) with three steps: (1) site dropdown + username field, pre-filled from `settings.profiles.first` when present, with chips for other remembered profiles; (2) game count choice 25 / 50 / 100 (default, labelled recommended) / 200 with a time line "about N min" computed as `games × 20 s` at depth 14 scaled by `reviewDepth / 14`; (3) "Start" button that calls `settings.useProfile` then `bulk.start`. While running it shows "Reviewing game X of N", a progress bar and Stop; on `done` the report appears automatically; on `failed` it shows `bulk.message` and a Retry. A small `InsightsUpdateRow` shows "Based on <site> · <name> · N games" with Update and Change account.

- [ ] **Step 1: Write failing widget tests**: `empty Insights shows the set-up card`; `username is prefilled from the remembered profile`; `Start saves the profile and starts a review of the chosen count` (fake reviewer records args); `progress and Stop are shown while running`; `failed shows the message and Retry`; `with enough reviewed games the report shows and Update is offered`.
- [ ] **Step 2: Run** `flutter test test/insights_setup_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** the card and integrate into `InsightsScreen` (keep the existing report code intact; wrap the empty state only).
- [ ] **Step 4: Run** `flutter test test/insights_setup_test.dart test/insights_test.dart test/render_screens_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(insights): guided set-up for new users"`

### Task 7: "Train this" from Insights weaknesses

**Files:**
- Create: `lib/training/weakness_themes.dart`
- Modify: `lib/ui/insights_screen.dart` (`_WeaknessTile`, and the "Work on" summary), `lib/ui/training/training_custom.dart` (`openCustomCollection`)
- Test: `test/weakness_themes_test.dart`, `test/insights_setup_test.dart`

**Interfaces:**
- Consumes: `WeaknessStat.title`, `Evidence`, `openCustomCollection(context, initial:)` (Task 3), `TrainingController.profile?.estimate`.
- Produces: `Set<String> themesForWeakness(String title)` mapping exactly: `Tactics` → `{fork, pin, skewer, discoveredAttack, hangingPiece, mate, doubleCheck}`; `Defence` → `{defensiveMove, escape, trappedPiece}`; `Converting advantages` → `{advantage, crushing}`; `Opening` → `{opening}`; `Quiet middlegames` → `{quietMove, middlegame}`; `Endgame` → `{endgame}`; any other title → empty set (button hidden). Also `CustomCriteria criteriaForWeakness(String title, double estimate)` with size 50, range `estimate−200 … estimate+100`.

- [ ] **Step 1: Write failing tests**: unit tests for each mapping row above and for an unknown title (empty); widget test `recurring weakness shows Train this and opens the builder pre-filled` (themes chips selected, size 50); `no Train this for "Not enough data"`.
- [ ] **Step 2: Run** `flutter test test/weakness_themes_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** the mapping and the button. If Training has no profile yet, the button first sends the user to Training set-up with a snack-bar explaining why.
- [ ] **Step 4: Run** `flutter test test/weakness_themes_test.dart test/insights_setup_test.dart` — Expected: PASS.
- [ ] **Step 5: Commit** `git add lib test && git commit -m "feat(insights): train a weakness with a custom collection"`

### Task 8: Docs, changelog, full verification

**Files:**
- Modify: `docs/TRAINING.md` (custom collections section; update the "Insights does not use it yet" note), `CHANGELOG.md` (new `## 1.8.0` entry), `README.md` (feature list), `pubspec.yaml` (`version: 1.8.0+13`), `installer/ply.iss` (`AppVersion "1.8.0"`).

- [ ] **Step 1:** Write the docs and version bumps; changelog wording in the existing plain style (Added: Custom collections, Review my games, guided Insights set-up, Train this).
- [ ] **Step 2: Run** `flutter analyze` — Expected: `No issues found`.
- [ ] **Step 3: Run** `flutter test` — Expected: all PASS.
- [ ] **Step 4: Run** `flutter build windows --release` then `ISCC installer\ply.iss` — Expected: `Ply-Setup-1.8.0.exe` produced.
- [ ] **Step 5: Commit** `git add docs CHANGELOG.md README.md pubspec.yaml installer/ply.iss && git commit -m "docs: custom collections and guided insights, bump to 1.8.0"`
