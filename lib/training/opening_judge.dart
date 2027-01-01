import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/openings.dart';
import 'habit_drill.dart' show MoveCheck, MoveEvaluator;

/// How a move in the opening is judged.
enum OpeningVerdict {
  /// In the opening book: never wrong.
  book,

  /// The engine's own choice.
  best,

  /// As good as the engine's choice, or nearly ([soundGap]).
  sound,

  /// Not as good, but no mistake: worth another try, at no cost.
  playable,

  /// Loses [openingMistakeLoss] points or more.
  mistake,

  /// Not in the book, and the engine could not say.
  unknown;

  bool get passes => this == book || this == best || this == sound;
}

/// Pawns a move may be behind the engine's choice and still pass.
const soundGap = 0.5;

class OpeningJudgement {
  const OpeningJudgement(
    this.verdict,
    this.san, {
    this.bestSan,
    this.loss = 0,
    this.replyPv = const [],
  });

  final OpeningVerdict verdict;
  final String san;

  /// The engine's choice; null when it was not asked.
  final String? bestSan;

  /// Points of winning chances lost against the engine's choice.
  final double loss;

  /// The opponent's best answer (UCI), for showing why a move fails.
  final List<String> replyPv;

  /// Said when the move passes. It names the engine's choice, so it must not
  /// be shown for a move that does not.
  String get passText {
    final other = bestSan == null || bestSan == san
        ? ''
        : ' Engine\'s top choice was $bestSan.';
    return switch (verdict) {
      OpeningVerdict.best => '$san is the best move.',
      OpeningVerdict.book => 'Sound move (book).$other',
      _ => 'Sound move (playable).$other',
    };
  }
}

/// The evaluation in pawns that gives [win] percent winning chances.
double pawnsOf(double win) {
  final w = win.clamp(0.01, 99.99);
  return (-math.log(100 / w - 1) / 0.00368208 / 100).clamp(-10.0, 10.0);
}

/// Judges [move] in [before]. The book comes first and needs no engine.
/// [best] is the engine's view of [before] when it is known already.
Future<OpeningJudgement> judgeOpeningMove({
  required Position before,
  required NormalMove move,
  required OpeningBook? book,
  MoveEvaluator? evaluate,
  MoveCheck? best,
}) async {
  final (after, san) = before.makeSan(move);
  String? bestSan(MoveCheck? b) {
    final m = b == null || b.pv.isEmpty ? null : Move.parse(b.pv.first);
    return m == null || !before.isLegal(m) ? null : before.makeSan(m).$2;
  }

  if (book?.contains(after) ?? false) {
    return OpeningJudgement(OpeningVerdict.book, san, bestSan: bestSan(best));
  }
  final top = best ?? await evaluate?.call(before.fen, before.turn);
  final topSan = bestSan(top);
  if (top == null || topSan == null) {
    return OpeningJudgement(OpeningVerdict.unknown, san);
  }
  if (san == topSan) {
    return OpeningJudgement(OpeningVerdict.best, san, bestSan: topSan);
  }
  final mine = await evaluate?.call(after.fen, before.turn);
  if (mine == null) return OpeningJudgement(OpeningVerdict.unknown, san);
  final loss = math.max(0.0, top.win - mine.win);
  return OpeningJudgement(
    loss >= openingMistakeLoss
        ? OpeningVerdict.mistake
        // Far ahead, half a pawn means nothing: two points always pass.
        : loss <= 2 || pawnsOf(top.win) - pawnsOf(mine.win) <= soundGap + 0.005
        ? OpeningVerdict.sound
        : OpeningVerdict.playable,
    san,
    bestSan: topSan,
    loss: loss,
    replyPv: mine.pv,
  );
}
