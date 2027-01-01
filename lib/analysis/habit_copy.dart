import 'habits.dart';

/// The wording Insights uses for habits. Every number comes from the
/// [HabitStat]; nothing here explains more than the detector measured.

String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String pct(double r) => '${(r * 100).round()}%';

/// Habits found by a static check of the position (a piece being loose, a
/// pawn shield...) rather than by an exact engine comparison.
bool habitIsEstimated(HabitId h) => const {
  HabitId.shieldPush,
  HabitId.delayedKing,
  HabitId.missedSimplify,
  HabitId.ignoredThreat,
  HabitId.pieceBlindSpot,
}.contains(h);

/// The habit's name, with its bucket (opening, piece, colour) when it has one.
String habitTitle(HabitStat s) {
  final k = s.key;
  return switch (s.habit) {
    _ when k.isEmpty => s.habit.label,
    HabitId.outOfBook => () {
      final i = k.indexOf('|');
      return '${s.habit.label} · ${k.substring(0, i)} · ${k.substring(i + 1)}';
    }(),
    HabitId.pieceBlindSpot =>
      '${s.habit.label} · ${k[0].toUpperCase()}${k.substring(1)}',
    _ => '${s.habit.label} · $k',
  };
}

/// "40% (8 of 20) against 10% in comparable moves".
String habitRateLine(HabitStat s) =>
    '${pct(s.rate)} (${s.hits} of ${s.exposed}) against ${pct(s.compRate)} '
    'in comparable moves';

/// One plain sentence about the habit, with its exact numbers.
String habitHeadline(HabitStat s) {
  final games = plural(s.games, 'game');
  return switch (s.habit) {
    HabitId.impulse =>
      'You rush critical moves: ${plural(s.hits, 'error')} in under 5 seconds '
          'across $games.',
    HabitId.timeTrouble =>
      'Short of time you go wrong more: ${s.hits} of ${s.exposed} moves with '
          'under a minute left lost 10 points or more.',
    HabitId.domino =>
      'One mistake tends to bring another: ${plural(s.hits, 'serious error')} '
          'within three moves of an earlier one, across $games.',
    HabitId.reflexiveTrade =>
      'You release tension early: ${plural(s.hits, 'equal trade')} in quiet '
          'positions cost 5 points or more, across $games.',
    HabitId.shieldPush =>
      'Pawn moves in front of your castled king cost 5 points or more '
          '${plural(s.hits, 'time')}, across $games.',
    HabitId.delayedKing =>
      'With your king still in the centre after move 10, '
          '${plural(s.hits, 'move')} went wrong and was punished.',
    HabitId.passiveKing =>
      'In queenless endgames you moved a piece ${plural(s.hits, 'time')} when '
          'Stockfish wanted the king.',
    HabitId.missedSimplify =>
      'When clearly ahead you skipped the trade Stockfish wanted '
          '${plural(s.hits, 'time')} and lost 8 points or more.',
    HabitId.missedPunish =>
      'After an opponent error you missed the best reply '
          '${plural(s.hits, 'time')}, across $games.',
    HabitId.ignoredThreat =>
      'You left a threatened piece alone and lost it ${plural(s.hits, 'time')}, '
          'across $games.',
    HabitId.pieceBlindSpot =>
      'A ${s.key} punishes ${s.hits} of your ${s.exposed} serious errors '
          'where a piece captured or gave check.',
    HabitId.outOfBook =>
      '${s.hits} of ${s.exposed} of your first moves out of theory lost 12 '
          'points or more (${habitTitle(s).split(' · ').skip(1).join(', ')}).',
    HabitId.colourGap =>
      'You make more mistakes with ${s.key}: ${pct(s.rate)} of moves against '
          '${pct(s.compRate)} with the other colour.',
  };
}

/// What the detector looked at, in one sentence, with the honest limits.
String habitExplain(HabitStat s) {
  final base = s.habit.description;
  final extra = switch (s.habit) {
    HabitId.timeTrouble =>
      ' Drilling positions does not train clock management; the games '
          'show where the clock ran low.',
    HabitId.domino =>
      ' Drilling these positions practises them, not how you react after a '
          'mistake.',
    _ when habitIsEstimated(s.habit) =>
      ' Estimated from a simple check of the position, not a full exchange '
          'analysis.',
    _ => '',
  };
  return '$base$extra';
}
