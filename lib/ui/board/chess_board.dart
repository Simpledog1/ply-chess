import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

import '../../chess/move_speed.dart';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../storage/piece_set_import.dart' show PieceSet;
import '../../storage/settings.dart' show PieceStyle;
import '../../theme/ply_theme.dart';
import 'board_shape.dart';

/// Such as wK for the white king.
String _codeOf(Piece p) =>
    '${p.color == Side.white ? 'w' : 'b'}${p.role.uppercaseLetter}';

String pieceAsset(Piece p, [PieceStyle style = PieceStyle.cburnett]) =>
    'assets/pieces/${style.name}/${_codeOf(p)}.svg';

/// Loads every built-in piece into flutter_svg's cache, so that neither the
/// first board frame nor a change of pieces flickers.
Future<void> precachePieces() async {
  for (final style in PieceStyle.values) {
    for (final side in Side.values) {
      for (final role in Role.values) {
        final loader = SvgAssetLoader(
          pieceAsset(Piece(color: side, role: role), style),
        );
        try {
          await svg.cache.putIfAbsent(
            loader.cacheKey(null),
            () => loader.loadBytes(null),
          );
        } catch (_) {
          // PieceImage draws another one in its place.
        }
      }
    }
  }
}

/// The pieces in use, read by [PieceImage]: the player's own [set], or
/// without one the built-in [style].
class PieceTheme extends ThemeExtension<PieceTheme> {
  const PieceTheme(this.set, [this.style = PieceStyle.cburnett]);
  final PieceSet? set;
  final PieceStyle style;

  @override
  PieceTheme copyWith({PieceSet? set, PieceStyle? style}) =>
      PieceTheme(set ?? this.set, style ?? this.style);

  @override
  PieceTheme lerp(PieceTheme? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// [theme] with these board colours and pieces.
ThemeData withBoardLook(
  ThemeData theme,
  BoardTheme board,
  PieceSet? pieces, [
  PieceStyle style = PieceStyle.cburnett,
]) => theme.copyWith(
  extensions: [
    for (final e in theme.extensions.values)
      if (e is! BoardTheme && e is! PieceTheme) e,
    board,
    PieceTheme(pieces, style),
  ],
);

/// One piece as the [PieceTheme] draws it. What can't be loaded is drawn with
/// the Cburnett piece.
class PieceImage extends StatelessWidget {
  const PieceImage(this.piece, {super.key, this.size});
  final Piece piece;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final label = '${piece.color.name} ${piece.role.name}';
    Widget builtIn([PieceStyle style = PieceStyle.cburnett]) =>
        SvgPicture.asset(
          pieceAsset(piece, style),
          width: size,
          height: size,
          semanticsLabel: label,
          errorBuilder: style == PieceStyle.cburnett
              ? null
              : (_, _, _) => builtIn(),
        );
    final theme = Theme.of(context).extension<PieceTheme>();
    if (theme == null) return builtIn();
    if (theme.set == null) return builtIn(theme.style);
    final art = theme.set!.art[_codeOf(piece)];
    if (art == null) return builtIn();
    if (art.isSvg) {
      return SvgPicture.memory(
        art.bytes,
        width: size,
        height: size,
        semanticsLabel: label,
        errorBuilder: (_, _, _) => builtIn(),
      );
    }
    return Image(
      // Unpacked no larger than a square on a big screen.
      image: ResizeImage(
        MemoryImage(art.bytes),
        width: 512,
        height: 512,
        policy: ResizeImagePolicy.fit,
      ),
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      semanticLabel: label,
      errorBuilder: (_, _, _) => builtIn(),
    );
  }
}

/// A small captured piece beside a player's name. The Cburnett ones are flat
/// silhouettes, so both colours show without a box behind them; other sets
/// are told apart by their colours and keep them.
class CapturedPiece extends StatelessWidget {
  const CapturedPiece(this.piece, {super.key, required this.tint});
  final Piece piece;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).extension<PieceTheme>();
    final image = PieceImage(piece, size: 15);
    return theme == null ||
            theme.set == null && theme.style == PieceStyle.cburnett
        ? ColorFiltered(
            colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
            child: image,
          )
        : image;
  }
}

class BoardArrow {
  const BoardArrow(
    this.from,
    this.to, [
    this.color = BoardColors.arrow,
    this.dashed = false,
  ]);
  final Square from;
  final Square to;
  final Color color;

  /// A thin broken line, for a move that is only a reminder.
  final bool dashed;
}

/// An interactive chessboard. Tap a piece then a destination, or drag it.
/// Promotions ask which piece to promote to.
class ChessBoard extends StatefulWidget {
  const ChessBoard({
    super.key,
    required this.position,
    required this.orientation,
    this.onMove,
    this.lastMove,
    this.lastMoveColor,
    this.arrows = const [],
    this.showCoordinates = true,
    this.badge,
    this.marks = const [],
    this.onBlocked,
    this.shapes = const [],
    this.onShape,
    this.onClearShapes,
    this.selected,
  });

  final Position position;
  final Side orientation;

  /// Null makes the board read-only.
  final void Function(NormalMove move)? onMove;
  final (Square, Square)? lastMove;

  /// Colour of the last-move squares (default: the usual yellow), e.g. red
  /// for a wrong puzzle move.
  final Color? lastMoveColor;
  final List<BoardArrow> arrows;
  final bool showCoordinates;

  /// Optional small marker drawn on a square (e.g. move classification).
  final (Square, Widget)? badge;

  /// Squares to call out, each with its colour: the captured piece, the
  /// forked targets, the mated king. Drawn as a tint with a ring.
  final List<(Square, Color)> marks;

  /// Told why when a piece can't be moved: it is the other side's turn, or
  /// the game is over.
  final void Function(String reason)? onBlocked;

  /// Arrows and circles drawn by hand. Right-drag draws an arrow and
  /// right-click a circle (Shift red, Alt blue, Ctrl yellow); [onShape] gets
  /// each one and [onClearShapes] a click on the board.
  final List<BoardShape> shapes;
  final void Function(BoardShape shape)? onShape;
  final VoidCallback? onClearShapes;

  /// Shown as selected while the player has selected nothing.
  final Square? selected;

  @override
  State<ChessBoard> createState() => _ChessBoardState();
}

class _ChessBoardState extends State<ChessBoard>
    with SingleTickerProviderStateMixin {
  /// Slides the pieces that moved when the position changes (stepping with
  /// the arrow keys, the engine's moves, a review following the game).
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  )..addListener(() => setState(() {}));

  /// Square a piece now standing on the key came from.
  Map<Square, Square> _slideFrom = const {};

  /// The player just moved a piece by hand; it is already where it belongs.
  bool _handMoved = false;

  Square? _selected;
  Square? _shapeFrom;
  Square? _shapeTo;
  Color _shapeColor = BoardColors.shapeGreen;
  Square? _dragFrom;
  Offset? _dragPos;
  late Map<Square, Set<Square>> _dests;

  @override
  void initState() {
    super.initState();
    _dests = makeLegalMoves(widget.position);
  }

  @override
  void didUpdateWidget(ChessBoard old) {
    super.didUpdateWidget(old);
    if (old.position != widget.position) {
      _dests = makeLegalMoves(widget.position);
      _selected = null;
      _dragFrom = null;
      final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      _slideFrom = _handMoved || still
          ? const {}
          : _slides(old.position.board, widget.position.board);
      if (_slideFrom.isNotEmpty) {
        _slide.duration = paced(const Duration(milliseconds: 140));
        _slide.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  /// For one move (or castling): where each piece that arrived came from.
  /// Bigger jumps just show the new position.
  static Map<Square, Square> _slides(Board a, Board b) {
    final gone = <Square>[], came = <Square>[];
    for (final s in Square.values) {
      final pa = a.pieceAt(s), pb = b.pieceAt(s);
      if (pa == pb) continue;
      if (pa != null) gone.add(s);
      if (pb != null) came.add(s);
    }
    if (came.isEmpty || came.length > 2) return const {};
    final out = <Square, Square>{};
    for (final to in came) {
      final piece = b.pieceAt(to);
      for (final from in gone) {
        if (a.pieceAt(from) == piece && !out.containsValue(from)) {
          out[to] = from;
          break;
        }
      }
    }
    return out;
  }

  bool get _interactive => widget.onMove != null && !widget.position.isGameOver;

  Square _squareAt(Offset local, double sq) {
    var file = (local.dx / sq).floor().clamp(0, 7);
    var rank = 7 - (local.dy / sq).floor().clamp(0, 7);
    if (widget.orientation == Side.black) {
      file = 7 - file;
      rank = 7 - rank;
    }
    return Square.fromCoords(File(file), Rank(rank));
  }

  Offset _origin(Square s, double sq) {
    final f = widget.orientation == Side.white ? s.file : 7 - s.file;
    final r = widget.orientation == Side.white ? 7 - s.rank : s.rank;
    return Offset(f * sq, r * sq);
  }

  bool _ownPiece(Square s) =>
      widget.position.board.pieceAt(s)?.color == widget.position.turn;

  Future<void> _tryMove(Square from, Square to) async {
    if (!(_dests[from]?.contains(to) ?? false)) return;
    final piece = widget.position.board.pieceAt(from)!;
    Role? promotion;
    if (piece.role == Role.pawn &&
        (to.rank == Rank.first || to.rank == Rank.eighth)) {
      promotion = await _askPromotion(piece.color);
      if (promotion == null) return;
    }
    setState(() => _selected = null);
    _handMoved = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _handMoved = false);
    widget.onMove!(NormalMove(from: from, to: to, promotion: promotion));
  }

  Future<Role?> _askPromotion(Side side) => showDialog<Role>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Promote to'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final r in [Role.queen, Role.rook, Role.bishop, Role.knight])
                IconButton(
                  tooltip: r.name,
                  iconSize: 56,
                  onPressed: () => Navigator.pop(ctx, r),
                  icon: PieceImage(Piece(color: side, role: r), size: 56),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  /// A piece was tried that can't move: say why.
  void _blocked(Square s) {
    final tell = widget.onBlocked;
    if (tell == null || widget.onMove == null) return;
    if (widget.position.board.pieceAt(s) == null) return;
    tell(
      widget.position.isGameOver
          ? 'Game over'
          : '${widget.position.turn == Side.white ? 'White' : 'Black'} to move',
    );
  }

  Widget _shapeInput(double sq, Widget child) {
    if (widget.onShape == null) return child;
    void stop() => setState(() => _shapeFrom = _shapeTo = null);
    return Listener(
      onPointerDown: (e) {
        if (e.buttons != kSecondaryMouseButton) return;
        final keys = HardwareKeyboard.instance;
        setState(() {
          _shapeFrom = _shapeTo = _squareAt(e.localPosition, sq);
          _shapeColor = keys.isShiftPressed
              ? BoardColors.shapeRed
              : keys.isAltPressed
              ? BoardColors.shapeBlue
              : keys.isControlPressed
              ? BoardColors.shapeYellow
              : BoardColors.shapeGreen;
        });
      },
      onPointerMove: (e) {
        if (_shapeFrom == null) return;
        setState(() => _shapeTo = _squareAt(e.localPosition, sq));
      },
      onPointerUp: (e) {
        final from = _shapeFrom;
        if (from == null) return;
        final color = _shapeColor;
        stop();
        widget.onShape!(
          BoardShape(from, _squareAt(e.localPosition, sq), color),
        );
      },
      onPointerCancel: (_) => stop(),
      child: child,
    );
  }

  void _onTap(Square s) {
    widget.onClearShapes?.call();
    if (!_interactive) return _blocked(s);
    final sel = _selected;
    if (sel != null && sel != s && (_dests[sel]?.contains(s) ?? false)) {
      _tryMove(sel, s);
    } else if (_ownPiece(s) && sel != s) {
      setState(() => _selected = s);
    } else {
      if (sel == null) _blocked(s);
      setState(() => _selected = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          // Squares a whole number of physical pixels wide, so square edges
          // and pieces are not smeared across two pixels at any window size
          // or display scaling (the board may come out up to 8 px smaller).
          final size = math.max(8, (c.maxWidth * dpr / 8).floor() * 8) / dpr;
          final sq = size / 8;
          final pos = widget.position;
          final king = pos.isCheck ? pos.board.kingOf(pos.turn) : null;
          final colors = Theme.of(context).extension<BoardTheme>();
          final shown = _selected ?? _dragFrom ?? widget.selected;
          final children = <Widget>[
            CustomPaint(
              size: Size.square(size),
              painter: _SquaresPainter(
                orientation: widget.orientation,
                light: colors?.light ?? BoardColors.light,
                dark: colors?.dark ?? BoardColors.dark,
                lastMove: widget.lastMove,
                lastMoveColor:
                    widget.lastMoveColor ??
                    colors?.lastMove ??
                    BoardColors.lastMove,
                marks: widget.marks,
                selected: shown,
                selectedColor: colors?.selected ?? BoardColors.selected,
                checkColor: colors?.check ?? BoardColors.check,
                dests: shown == null ? const {} : (_dests[shown] ?? const {}),
                occupied: (s) => pos.board.pieceAt(s) != null,
                ownPiece: _ownPiece,
                check: king,
                coordinates: widget.showCoordinates,
                textStyle: Theme.of(context).textTheme.labelSmall!,
              ),
            ),
          ];
          for (final (s, p) in pos.board.pieces) {
            if (s == _dragFrom && _dragPos != null) continue;
            var o = _origin(s, sq);
            final from = _slideFrom[s];
            if (from != null && _slide.isAnimating) {
              o = Offset.lerp(
                _origin(from, sq),
                o,
                Curves.easeOut.transform(_slide.value),
              )!;
            }
            children.add(
              Positioned(
                left: o.dx,
                top: o.dy,
                width: sq,
                height: sq,
                child: IgnorePointer(child: PieceImage(p)),
              ),
            );
          }
          final drawn = [
            ...widget.shapes,
            // The one being drawn, while the button is down.
            if (_shapeFrom != null)
              BoardShape(_shapeFrom!, _shapeTo ?? _shapeFrom!, _shapeColor),
          ];
          final circles = [
            for (final s in drawn)
              if (s.circle) (_origin(s.from, sq), s.color),
          ];
          if (circles.isNotEmpty) {
            children.add(
              IgnorePointer(
                child: CustomPaint(
                  size: Size.square(size),
                  painter: _CirclePainter(circles, sq),
                ),
              ),
            );
          }
          final lines = [
            for (final a in widget.arrows)
              (_origin(a.from, sq), _origin(a.to, sq), a.color, a.dashed),
            for (final s in drawn)
              if (!s.circle)
                (
                  _origin(s.from, sq),
                  _origin(s.to, sq),
                  s.color.withValues(alpha: 0.85),
                  false,
                ),
          ];
          if (lines.isNotEmpty) {
            children.add(
              IgnorePointer(
                child: CustomPaint(
                  size: Size.square(size),
                  painter: _ArrowPainter(lines, sq),
                ),
              ),
            );
          }
          final badge = widget.badge;
          if (badge != null) {
            final o = _origin(badge.$1, sq);
            final d = sq * 0.42;
            children.add(
              Positioned(
                left: math.min(o.dx + sq - d * 0.7, size - d),
                top: math.max(o.dy - d * 0.3, 0),
                width: d,
                height: d,
                child: IgnorePointer(child: badge.$2),
              ),
            );
          }
          final dragPiece = _dragFrom == null
              ? null
              : pos.board.pieceAt(_dragFrom!);
          if (dragPiece != null && _dragPos != null) {
            final d = sq * 1.3;
            children.add(
              Positioned(
                left: _dragPos!.dx - d / 2,
                top: _dragPos!.dy - d * 0.75,
                width: d,
                height: d,
                child: IgnorePointer(child: PieceImage(dragPiece)),
              ),
            );
          }
          final board = _shapeInput(
            sq,
            Semantics(
              label: 'Chessboard',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _onTap(_squareAt(d.localPosition, sq)),
                onPanStart: (d) {
                  widget.onClearShapes?.call();
                  if (!_interactive) return;
                  final s = _squareAt(d.localPosition, sq);
                  if (_ownPiece(s)) {
                    setState(() {
                      _dragFrom = s;
                      _selected = s;
                      _dragPos = d.localPosition;
                    });
                  } else {
                    _blocked(s);
                  }
                },
                onPanUpdate: (d) {
                  if (_dragFrom != null) {
                    setState(() => _dragPos = d.localPosition);
                  }
                },
                onPanEnd: (_) {
                  final from = _dragFrom, at = _dragPos;
                  setState(() {
                    _dragFrom = null;
                    _dragPos = null;
                  });
                  if (from == null || at == null) return;
                  final to = _squareAt(at, sq);
                  if (to != from) _tryMove(from, to);
                },
                onPanCancel: () => setState(() {
                  _dragFrom = null;
                  _dragPos = null;
                }),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(controlRadius),
                  child: Stack(clipBehavior: Clip.none, children: children),
                ),
              ),
            ),
          );
          return Align(
            alignment: Alignment.topLeft,
            child: _PixelSnap(
              dpr: dpr,
              child: SizedBox.square(dimension: size, child: board),
            ),
          );
        },
      ),
    );
  }
}

/// Paints its child shifted by under one physical pixel so that the child's
/// top-left corner falls on a whole physical pixel.
/// shortcut: the shift is computed when painting; a board inside a scrolled
/// layer that moves without repainting could be off by a fraction of a pixel
/// until its next repaint. Fine for kiv's fixed board placements.
class _PixelSnap extends SingleChildRenderObjectWidget {
  const _PixelSnap({required this.dpr, super.child});
  final double dpr;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPixelSnap(dpr);

  @override
  void updateRenderObject(BuildContext context, _RenderPixelSnap r) =>
      r.dpr = dpr;
}

class _RenderPixelSnap extends RenderProxyBox {
  _RenderPixelSnap(this._dpr);

  double _dpr;
  set dpr(double v) {
    if (v == _dpr) return;
    _dpr = v;
    markNeedsPaint();
  }

  Offset _shift = Offset.zero;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final global = MatrixUtils.transformPoint(
      getTransformTo(null),
      Offset.zero,
    );
    double snap(double v) => (v * _dpr).roundToDouble() / _dpr;
    _shift = Offset(snap(global.dx), snap(global.dy)) - global;
    context.paintChild(child, offset + _shift);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      super.hitTestChildren(result, position: position - _shift);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
}

class _SquaresPainter extends CustomPainter {
  _SquaresPainter({
    required this.orientation,
    required this.light,
    required this.dark,
    required this.lastMove,
    required this.lastMoveColor,
    required this.marks,
    required this.selected,
    required this.selectedColor,
    required this.checkColor,
    required this.dests,
    required this.occupied,
    required this.ownPiece,
    required this.check,
    required this.coordinates,
    required this.textStyle,
  });

  final Side orientation;
  final Color light;
  final Color dark;
  final (Square, Square)? lastMove;
  final Color lastMoveColor;
  final List<(Square, Color)> marks;
  final Square? selected;
  final Color selectedColor;
  final Color checkColor;
  final Set<Square> dests;
  final bool Function(Square) occupied;
  final bool Function(Square) ownPiece;
  final Square? check;
  final bool coordinates;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final sq = size.width / 8;
    Rect rect(Square s) {
      final f = orientation == Side.white ? s.file : 7 - s.file;
      final r = orientation == Side.white ? 7 - s.rank : s.rank;
      return Rect.fromLTWH(f * sq, r * sq, sq, sq);
    }

    for (final s in Square.values) {
      final lightSquare = (s.file + s.rank).isOdd;
      canvas.drawRect(rect(s), Paint()..color = lightSquare ? light : dark);
    }
    final lm = lastMove;
    if (lm != null) {
      for (final s in [lm.$1, lm.$2]) {
        canvas.drawRect(rect(s), Paint()..color = lastMoveColor);
      }
    }
    for (final (s, c) in marks) {
      final r = rect(s);
      canvas.drawRect(r, Paint()..color = c.withValues(alpha: 0.4));
      canvas.drawRect(
        r.deflate(sq * 0.05),
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = sq * 0.08,
      );
    }
    if (selected != null) {
      canvas.drawRect(rect(selected!), Paint()..color = selectedColor);
    }
    final k = check;
    if (k != null) {
      final r = rect(k);
      canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              checkColor,
              checkColor.withValues(alpha: checkColor.a * 0.6),
              checkColor.withValues(alpha: 0),
            ],
            stops: const [0, 0.35, 0.9],
          ).createShader(r),
      );
    }
    for (final d in dests) {
      if (ownPiece(d)) continue; // castling written as king-takes-rook
      final r = rect(d);
      if (occupied(d)) {
        canvas.drawCircle(
          r.center,
          sq * 0.46,
          Paint()
            ..color = BoardColors.dot
            ..style = PaintingStyle.stroke
            ..strokeWidth = sq * 0.08,
        );
      } else {
        canvas.drawCircle(
          r.center,
          sq * 0.16,
          Paint()..color = BoardColors.dot,
        );
      }
    }
    if (coordinates) {
      for (var i = 0; i < 8; i++) {
        final file = orientation == Side.white ? i : 7 - i;
        final rank = orientation == Side.white ? 7 - i : i;
        final edgeRank = orientation == Side.white ? 0 : 7;
        final edgeFile = orientation == Side.white ? 0 : 7;
        // Files along the bottom edge, ranks along the left edge.
        _text(
          canvas,
          'abcdefgh'[file],
          Offset(i * sq + sq - 2, size.height - 2),
          (file + edgeRank).isOdd,
          sq,
          alignEnd: true,
        );
        _text(
          canvas,
          '${rank + 1}',
          Offset(2, i * sq + 1),
          (edgeFile + rank).isOdd,
          sq,
        );
      }
    }
  }

  void _text(
    Canvas c,
    String s,
    Offset at,
    bool onLight,
    double sq, {
    bool alignEnd = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: textStyle.copyWith(
          fontSize: sq * 0.2,
          fontWeight: FontWeight.w600,
          color: onLight ? dark : light,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = alignEnd ? Offset(at.dx - tp.width, at.dy - tp.height) : at;
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(_SquaresPainter old) =>
      old.orientation != orientation ||
      old.light != light ||
      old.dark != dark ||
      old.lastMove != lastMove ||
      old.lastMoveColor != lastMoveColor ||
      !listEquals(old.marks, marks) ||
      old.selected != selected ||
      old.dests != dests ||
      old.check != check ||
      old.coordinates != coordinates;
}

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.circles, this.sq);
  final List<(Offset, Color)> circles;
  final double sq;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (o, color) in circles) {
      canvas.drawCircle(
        o + Offset(sq / 2, sq / 2),
        sq * 0.44,
        Paint()
          ..color = color.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = sq * 0.07,
      );
    }
  }

  @override
  bool shouldRepaint(_CirclePainter old) => true;
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.arrows, this.sq);
  final List<(Offset, Offset, Color, bool dashed)> arrows;
  final double sq;

  @override
  void paint(Canvas canvas, Size size) {
    final half = Offset(sq / 2, sq / 2);
    for (final (a, b, color, dashed) in arrows) {
      final from = a + half, to = b + half;
      final dir = to - from;
      final len = dir.distance;
      if (len == 0) continue;
      final u = dir / len;
      final head = sq * 0.42;
      final end = to - u * head;
      final paint = Paint()
        ..color = color
        ..strokeWidth = sq * (dashed ? 0.1 : 0.16)
        ..strokeCap = StrokeCap.round;
      if (dashed) {
        final stop = len - head;
        for (var at = sq * 0.2; at < stop; at += sq * 0.32) {
          final to = math.min(at + sq * 0.14, stop);
          canvas.drawLine(from + u * at, from + u * to, paint);
        }
      } else {
        canvas.drawLine(from + u * sq * 0.2, end, paint);
      }
      final n = Offset(-u.dy, u.dx);
      canvas.drawPath(
        Path()
          ..moveTo(to.dx, to.dy)
          ..lineTo(end.dx + n.dx * head * 0.6, end.dy + n.dy * head * 0.6)
          ..lineTo(end.dx - n.dx * head * 0.6, end.dy - n.dy * head * 0.6)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => true;
}
