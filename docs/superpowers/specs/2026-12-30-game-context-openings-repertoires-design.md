# Game context, honest opening mistakes and repertoires

Approved on 2026-12-30. Local first, no AI, no server of our own; every rule is
deterministic.

## Why

- A position from your own game is worth more when you remember the game.
- The Opening Trainer called sound moves mistakes, because it treated "not in
  the list of named lines" as "bad".
- Opening study should follow lines the player chose, not isolated positions.

## 1. Your Blunders and Habit Drills

- A banner: opponent, move number, the move played and what it was, time spent.
- "Show my game move" draws a dashed arrow. Off by default.
- Step back up to two half-moves, then snap back to the puzzle.
- Repeating the game move is called out.
- After solving or giving up: "See why my game move failed" (the stored engine
  line, else one short search).
- Blunders kept before this change find their game by position. If the game is
  gone there is one step back and no opponent name.

## 2. Opening mistakes

- Only analysed games are judged, up to the player's first 10 moves.
- Flagged: a move that is not in the book **and** loses 12 or more points of
  winning chances. All such moves count, not only the first one out of book.
- In a drill a move passes when it is in the book or within 0.5 pawns of the
  engine's best. Between that and 12 points it is "playable, try again" and
  costs nothing: not the clean run, not the schedule.
- Mistakes are grouped by opening and colour; the most frequent first.
- The moves before the mistake play by themselves.
- The best move stays hidden until the player finds it or gives up.
- Today's opening warning uses the same 12 points.

## 3. Repertoires

- Sources: a Lichess study address, PGN (pasted or a file), a YouTube address
  whose description holds a study address or a PGN. Every YouTube failure ends
  in a message and a button that searches Lichess studies.
- The whole tree is kept: variations, comments, arrows and coloured squares.
- Moves the author marked `?` or `??` are never asked of the player.
  The opponent's marked moves stay, to practise refuting them.
- Positions are identified without the move counters, so a transposition or a
  shared start is one item. Progress survives importing a study again.
- Each position comes back after 1, 3, 7, 21 and 60 days.
- A sound move the study does not have is no miss: Ply names the study's move
  and the position keeps its place in the schedule. A playable one asks for
  another try at no cost. Only a real mistake or giving up is a miss.
- The author's arrows and comments that give the answer away wait until the
  player has answered.

## Approaches considered

- *Judging unanalysed games with a quick search on opening the trainer*:
  slow and competes with the bulk review. Instead the trainer offers to
  analyse them.
- *A schedule per line*: shared first moves would be drilled once per line.
  A schedule per position was chosen.
- *YouTube Data API*: needs a key. The public page is read instead.
