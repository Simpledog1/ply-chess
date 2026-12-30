import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../../analysis/eval.dart';
import '../../theme/ply_theme.dart' show controlRadius;

/// Vertical bar showing White's winning chances; White's share is drawn on
/// the side of the board where White sits. The score sits at the end of the
/// side that is ahead.
class EvalBar extends StatelessWidget {
  const EvalBar({
    super.key,
    required this.eval,
    required this.orientation,
    this.width = 24,
  });

  final Eval? eval;
  final Side orientation;
  final double width;

  /// `+0.8`, `-1.4`, `+12`, `M3` or the result, short enough for the bar.
  static String _score(Eval e) {
    if (e.isMate) {
      return e.mateIn == 0 ? (e.whiteMates ? '1-0' : '0-1') : 'M${e.mateIn}';
    }
    final v = e.cp! / 100;
    final text = v.abs() >= 10
        ? v.abs().round().toString()
        : v.abs().toStringAsFixed(1);
    return '${v > 0
        ? '+'
        : v < 0
        ? '-'
        : ''}$text';
  }

  @override
  Widget build(BuildContext context) {
    final w = (eval?.whiteWinPercent ?? 50) / 100;
    final whiteAtBottom = orientation == Side.white;
    final label = eval == null ? '' : _score(eval!);
    final whiteAhead = w >= 0.5;
    // On a light page the bar is framed, and its two halves are as far apart
    // as they can be; on the dark page it keeps its softer colours.
    final light = Theme.of(context).brightness == Brightness.light;
    final black = light ? const Color(0xFF2E2E2E) : const Color(0xFF3A3A3A);
    final white = light ? const Color(0xFFFFFFFF) : const Color(0xFFF2F2F2);
    return Semantics(
      label: eval == null ? 'No evaluation' : 'Evaluation ${eval!.label}',
      child: Container(
        width: width,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(controlRadius),
          border: Border.all(
            color: light ? const Color(0x66000000) : const Color(0x00000000),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(controlRadius),
          child: LayoutBuilder(
            builder: (context, c) {
              final h = c.maxHeight;
              return Stack(
                children: [
                  Container(color: black),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    left: 0,
                    right: 0,
                    top: whiteAtBottom ? h * (1 - w) : 0,
                    height: h * w,
                    child: Container(color: white),
                  ),
                  // The even mark, so the middle can be read at a glance.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: h / 2 - 0.5,
                    height: 1,
                    child: const ColoredBox(color: Color(0x998A8A8A)),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    // Label sits at the end of the side that is ahead.
                    top: whiteAhead == whiteAtBottom ? null : 4,
                    bottom: whiteAhead == whiteAtBottom ? 4 : null,
                    // Shrunk when it is too wide: a cut score reads as
                    // another score.
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: whiteAhead ? black : white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
