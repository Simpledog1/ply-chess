import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/ply_theme.dart';
import '../../training/refutation.dart';
import '../../training/training_controller.dart' show MoveFeedback;
import 'board_shape.dart';
import 'chess_board.dart';

/// Marks on the board. The squares are the same in light and dark mode, so
/// these are too: Catppuccin Latte's, which stand out on every board colour.
const feedbackRed = Color(0xFFD20F39);
const feedbackAmber = Color(0xFFDF8E1D);
const feedbackGreen = Color(0xFF40A02B);

/// A round marker for a square.
Widget feedbackMark(IconData icon, Color color, {Color? iconColor}) =>
    Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black45)],
      ),
      child: Icon(icon, size: 16, color: iconColor ?? Colors.white),
    );

/// The board of every trainer: it shows how the last move went (red ✗ with a
/// shake, green ✓, amber ⓘ for a fine move that repeats a habit), a hint, an
/// arrow, and plays a [demo] (how a wrong move is punished, or the better
/// move) with the decisive squares marked.
///
/// While the demo plays, and while it holds its last frame, the board takes
/// every click, Esc and Space as "back to my turn": it cancels the demo, calls
/// [onDemoCancel] and never lets that click select or move a piece.
class FeedbackBoard extends StatefulWidget {
  const FeedbackBoard({
    super.key,
    required this.position,
    required this.orientation,
    this.showCoordinates = true,
    this.feedback = MoveFeedback.none,
    this.feedbackId = 0,
    this.lastMove,
    this.markMove,
    this.hintFrom,
    this.arrow,
    this.arrowColor,
    this.gameMove,
    this.shapes = const [],
    this.onMove,
    this.demo,
    this.onDemoCancel,
  });

  final Position position;
  final Side orientation;
  final bool showCoordinates;

  /// How the last move went; [feedbackId] changes with every move so the
  /// shake replays.
  final MoveFeedback feedback;
  final int feedbackId;

  /// The last move made, in the usual colour.
  final (Square, Square)? lastMove;

  /// The player's move that [feedback] is about: its squares take the
  /// feedback colour and its target the badge. For a habit retry the board
  /// shows the start position, so it is drawn as an amber arrow instead.
  final (Square, Square)? markMove;

  /// A hint: the piece to move, and the move (an arrow).
  final Square? hintFrom;
  final (Square, Square)? arrow;
  final Color? arrowColor;

  /// The move the player made in their game, as a dashed arrow.
  final (Square, Square)? gameMove;

  /// Arrows and circles that belong to the position (a study's).
  final List<BoardShape> shapes;

  /// Null makes the board read-only.
  final void Function(NormalMove move)? onMove;

  final DemoPlayer? demo;

  /// The player cancelled the demo (click, Esc or Space): put the board back.
  final VoidCallback? onDemoCancel;

  @override
  State<FeedbackBoard> createState() => _FeedbackBoardState();
}

class _FeedbackBoardState extends State<FeedbackBoard> {
  final _focus = FocusNode(debugLabel: 'feedback board', skipTraversal: true);

  /// A click that cancelled the demo is still down: its release is not a
  /// click on the board.
  bool _swallow = false;
  bool _wasActive = false;

  /// Arrows and circles the player drew, also while pieces are locked. They
  /// go when the position changes.
  final _shapes = <BoardShape>[];

  @override
  void didUpdateWidget(FeedbackBoard old) {
    super.didUpdateWidget(old);
    if (widget.position.fen != old.position.fen) _shapes.clear();
  }

  bool get _active {
    final d = widget.demo;
    return d != null && (d.playing || d.done);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _cancel() {
    widget.demo?.cancel();
    widget.onDemoCancel?.call();
  }

  void _release() {
    if (_swallow) setState(() => _swallow = false);
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.demo;
    return ListenableBuilder(
      listenable: demo ?? const _Never(),
      builder: (context, _) {
        final active = _active;
        if (active && !_wasActive) {
          // Keys go to the board, not to a button that was focused.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _focus.requestFocus();
          });
        }
        _wasActive = active;
        final frame = active ? demo!.frame : null;
        final bad = demo != null && !demo.demo.good;
        final demoColor = bad ? feedbackRed : feedbackGreen;
        final fb = active ? MoveFeedback.none : widget.feedback;
        final wrong = fb == MoveFeedback.wrong;
        final good = fb == MoveFeedback.correct || fb == MoveFeedback.solved;
        final retry = fb == MoveFeedback.retry;
        final mark = active ? null : widget.markMove;
        final tint = wrong
            ? feedbackRed
            : good
            ? feedbackGreen
            : retry
            ? feedbackAmber
            : null;
        final frameColor = active ? demoColor : tint;
        (Square, Widget)? badge;
        if (mark != null && wrong) {
          badge = (mark.$2, feedbackMark(Icons.close, feedbackRed));
        } else if (mark != null && good) {
          badge = (mark.$2, feedbackMark(Icons.check, feedbackGreen));
        } else if (mark != null && retry) {
          badge = (
            mark.$2,
            feedbackMark(Icons.info, feedbackAmber, iconColor: Colors.black87),
          );
        } else if (!active && widget.hintFrom != null && widget.arrow == null) {
          badge = (
            widget.hintFrom!,
            feedbackMark(
              Icons.lightbulb,
              feedbackAmber,
              iconColor: Colors.black87,
            ),
          );
        }
        final arrows = <BoardArrow>[
          if (frame?.arrow case final a?)
            BoardArrow(a.$1, a.$2, demoColor.withValues(alpha: 0.85))
          else if (!active && retry && mark != null)
            BoardArrow(mark.$1, mark.$2, feedbackAmber.withValues(alpha: 0.9))
          else if (!active && widget.arrow != null)
            BoardArrow(
              widget.arrow!.$1,
              widget.arrow!.$2,
              widget.arrowColor ?? BoardColors.arrow,
            ),
          if (widget.gameMove case final g? when !active)
            BoardArrow(g.$1, g.$2, feedbackAmber.withValues(alpha: 0.9), true),
        ];
        final lastMove = active ? frame!.lastMove : (mark ?? widget.lastMove);
        final board = LayoutBuilder(
          builder: (context, c) {
            final size = math.min(c.maxWidth, c.maxHeight);
            return _Shake(
              trigger: wrong ? widget.feedbackId : 0,
              child: SizedBox.square(
                dimension: size,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(controlRadius),
                    border: Border.all(
                      color:
                          frameColor?.withValues(alpha: 0.85) ??
                          Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: ChessBoard(
                    position: active ? frame!.position : widget.position,
                    orientation: widget.orientation,
                    showCoordinates: widget.showCoordinates,
                    lastMove: lastMove,
                    lastMoveColor: !active && mark != null && tint != null
                        ? tint.withValues(alpha: 0.55)
                        : null,
                    arrows: arrows,
                    badge: badge,
                    marks: [
                      if (frame != null)
                        for (final s in frame.marks) (s, demoColor),
                    ],
                    onMove: active ? null : widget.onMove,
                    shapes: active ? const [] : [...widget.shapes, ..._shapes],
                    onShape: (s) => setState(() => _shapes.toggle(s)),
                    onClearShapes: () => setState(_shapes.clear),
                  ),
                ),
              ),
            );
          },
        );
        return Focus(
          focusNode: _focus,
          onKeyEvent: (node, e) {
            if (_active &&
                e is KeyDownEvent &&
                (e.logicalKey == LogicalKeyboardKey.escape ||
                    e.logicalKey == LogicalKeyboardKey.space)) {
              _cancel();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Listener(
            onPointerDown: (_) {
              if (!_active) return;
              setState(() => _swallow = true);
              _cancel();
            },
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: AbsorbPointer(absorbing: active || _swallow, child: board),
          ),
        );
      },
    );
  }
}

/// A [Listenable] that never fires, for a board with no demo.
class _Never implements Listenable {
  const _Never();
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

/// Shakes its child sideways briefly whenever [trigger] changes to a
/// non-zero value. Skipped when the system asks for reduced motion.
class _Shake extends StatefulWidget {
  const _Shake({required this.trigger, required this.child});
  final int trigger;
  final Widget child;

  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(_Shake old) {
    super.didUpdateWidget(old);
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.trigger != 0 && widget.trigger != old.trigger && !calm) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final v = _c.value;
      final dx = v == 0 || v == 1
          ? 0.0
          : math.sin(v * math.pi * 6) * 8 * (1 - v);
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
  );
}
