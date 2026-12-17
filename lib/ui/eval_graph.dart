import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../theme/ply_theme.dart';

const accuracyNote =
    'Accuracy follows the Lichess formula: each move scores 0–100 from how much '
    'it lowered your winning chances, as estimated by Stockfish at a fixed depth. '
    'Ply reports the plain average over your moves. It is an estimate: it depends on '
    'search depth, treats every move equally (easy recaptures count as much as hard '
    'decisions), and is not comparable with other sites\' numbers. Best moves and forced '
    'moves score 100.';

/// White's winning chances after every ply; tap to jump to a position, and
/// hover for the move and how the evaluation changed.
class EvalGraph extends StatefulWidget {
  const EvalGraph({
    super.key,
    required this.review,
    required this.moves,
    required this.current,
    required this.onTap,
  });
  final GameReview review;
  final List<MoveReview?> moves;
  final int current;
  final void Function(int ply) onTap;

  @override
  State<EvalGraph> createState() => _EvalGraphState();
}

class _EvalGraphState extends State<EvalGraph> {
  /// The position under the pointer.
  int? _hover;

  /// `19... Qxd4??`; counted from the standard start.
  // shortcut: a game that starts from a FEN gets move numbers from move 1.
  String _title(int position) {
    final m = position == 0 ? null : widget.moves[position - 1];
    if (m == null) return position == 0 ? 'Start' : 'Position $position';
    final number = m.ply ~/ 2 + 1;
    return '$number${m.ply.isEven ? '.' : '...'} ${m.san}${classSymbol(m.cls)}';
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.review.positions.length;
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        int at(Offset o) =>
            ((o.dx / c.maxWidth) * (n - 1)).round().clamp(0, n - 1);
        final hover = _hover;
        final m = hover == null || hover == 0 ? null : widget.moves[hover - 1];
        return MouseRegion(
          onHover: (e) => setState(() => _hover = at(e.localPosition)),
          onExit: (_) => setState(() => _hover = null),
          child: Stack(
            children: [
              GestureDetector(
                onTapUp: (d) => widget.onTap(at(d.localPosition)),
                child: CustomPaint(
                  size: Size(c.maxWidth, c.maxHeight),
                  painter: _GraphPainter(
                    widget.review,
                    widget.moves,
                    widget.current,
                    theme.colorScheme,
                    hover,
                  ),
                ),
              ),
              if (hover != null)
                Positioned(
                  left: (c.maxWidth * hover / (n - 1) - 70).clamp(
                    0.0,
                    (c.maxWidth - 140).clamp(0.0, double.infinity),
                  ),
                  top: 4,
                  width: 140,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.sm,
                        vertical: Space.xs,
                      ),
                      decoration: BoxDecoration(
                        color: p.raised,
                        borderRadius: BorderRadius.circular(controlRadius),
                        border: Border.all(color: p.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (m != null && m.cls.isError) ...[
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: classColor(m.cls),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  _title(hover),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            m == null
                                ? (widget.review.positions[hover]?.eval.label ??
                                      '')
                                : '${m.before.label} › ${m.after.label}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter(this.review, this.moves, this.current, this.scheme, this.hover);
  final GameReview review;
  final List<MoveReview?> moves;
  final int current;
  final ColorScheme scheme;
  final int? hover;

  @override
  void paint(Canvas canvas, Size size) {
    final n = review.positions.length;
    if (n < 2) return;
    double x(int i) => size.width * i / (n - 1);
    double y(double w) => size.height * (1 - w / 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      Paint()..color = const Color(0xFF2A3039),
    );
    final path = Path()..moveTo(0, size.height);
    double last = 50;
    for (var i = 0; i < n; i++) {
      final p = review.positions[i];
      last = p?.eval.whiteWinPercent ?? last;
      path.lineTo(x(i), y(last));
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
    );
    canvas.drawPath(path, Paint()..color = const Color(0xFFE3E7EC));
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()
        ..color = scheme.primary.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(x(current.clamp(0, n - 1)), 0),
      Offset(x(current.clamp(0, n - 1)), size.height),
      Paint()
        ..color = scheme.primary
        ..strokeWidth = 2,
    );
    final h = hover;
    if (h != null) {
      canvas.drawLine(
        Offset(x(h), 0),
        Offset(x(h), size.height),
        Paint()
          ..color = scheme.onSurface.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
    }
    for (final m in moves) {
      if (m == null || !m.cls.isError) continue;
      final p = review.positions[m.ply + 1];
      if (p == null) continue;
      canvas.drawCircle(
        Offset(x(m.ply + 1), y(p.eval.whiteWinPercent)),
        4,
        Paint()..color = classColor(m.cls),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}
