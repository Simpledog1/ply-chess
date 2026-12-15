# Custom puzzle collections and guided Insights

Status: approved by the owner in conversation (2026-12-15), apart from the
calls marked "(my call)", which are proposals to check.

## Intent
Puzzle Training only offers three preset sizes and builds the rest itself.
Insights only works on games reviewed one by one. The owner wants (1) to
choose their own puzzle collection, and (2) Insights fed from the player
database with a set-up that is easy for a first-time user, so that a
weakness found in Insights can be trained in one click.

## Goals
- Custom collection: any size, rating range, chosen themes, and how many
  puzzles may repeat earlier collections. A live count of matching puzzles
  before starting. The three-cycle method is unchanged.
- "Review my games" in the player database: engine-review the last N games
  in the background, save them, and feed Insights.
- Guided Insights set-up (below).
- "Train this" on each recurring weakness: opens a custom collection
  pre-filled with matching themes and the player's puzzle rating.

## Non-goals
- No change to the recommender's automatic collections (default stays).
- No new puzzle sources beyond the bundled pack and existing downloads.
- No account login; public games only, as today.

## Anti-goals
- Never silently build a smaller collection than asked (existing Shortage
  rule applies; offer download / reuse / smaller size).
- Never present puzzle results as proof of weaknesses in real games.
- Background review must not freeze the app or hide how long it will take.

## Constraints
- Offline after download; JSON files in the data folder, atomic writes.
- Reuse: `buildCollection` / `CollectionPlan` / `Shortage`, saved
  `Profile` (site + username), `GameStore` with profile keys, the existing
  analysis engine and `GameReview`, `TrainingInsightsSource`.
- Windows desktop first; must not break Android layouts.

## Guided Insights set-up (my call, to check)
Empty Insights becomes a three-step card instead of "not enough data":
1. Pick account: site + username (pre-filled from a remembered profile).
2. Pick how many games (25 / 50 / 100 recommended / 200) with a rough time
   estimate; speed choice defaults sensibly.
3. One "Start" button: download, review in the background with a progress
   bar and Stop, then show the report. Re-opening Insights later offers
   "Update" which reviews only games not yet reviewed.
Insights shows which account it is based on and lets the user switch.

## Approaches considered
A. Custom builder as a new screen on top of `buildCollection`, bulk review
   as a queue feeding `GameStore` (chosen). Reuses the tested pieces;
   smallest new surface.
B. Rewrite collection building as a query language over the catalogue.
   More flexible, far larger, not asked for.
C. Insights computed straight from raw player-database PGNs without engine
   review. Fast, but can only give opening/results stats, not weaknesses.
Owner approved the design built on A.

## Decided by the owner
Custom collections as described; bulk review button; "Train this" link;
Insights set-up must be friendly for new users.

## Left to the builder
Exact UI layout; time estimate formula; theme list grouping; progress
persistence if the app closes mid-review (resume is nice-to-have);
tests per existing patterns (`training_test`, `insights_test`,
`player_database_test`, UI render tests).
