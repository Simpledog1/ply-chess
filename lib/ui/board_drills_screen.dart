import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';

import '../analysis/review.dart';
import '../audio/sounds.dart';
import '../training/coordinates.dart';
import 'board/chess_board.dart';
import 'services.dart';
import 'shortcuts.dart';
import '../theme/ply_theme.dart';

/// Learning the board: a labelled board to study, and timed drills for square
/// names, colours and move notation.
class BoardDrillsScreen extends StatefulWidget {
  const BoardDrillsScreen({super.key});

  static const roundSeconds = 30;

  @override
  State<BoardDrillsScreen> createState() => _BoardDrillsScreenState();
}

class _BoardDrillsScreenState extends State<BoardDrillsScreen> {
  final _random = Random();
  late final _stats = CoordinateStats(Services.of(context).settings.dir);

  /// Which page is shown; null is the study board.
  ValueNotifier<Drill?>? _page;
  Drill? get _drill => _page?.value;
  Side _side = Side.white;

  Timer? _clock;
  int _left = 0;
  int _score = 0;
  int _wrong = 0;
  String? _message;
  bool _good = true;

  Square _target = Square.e4;
  MoveQuestion? _move;

  /// The file typed so far when naming a square.
  String _typed = '';

  bool get _running => _clock != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final page = Services.of(context).drill;
    if (page == _page) return;
    _page?.removeListener(_reset);
    _page = page..addListener(_reset);
  }

  @override
  void dispose() {
    _page?.removeListener(_reset);
    _clock?.cancel();
    super.dispose();
  }

  /// A round never carries over to another page.
  void _reset() {
    _clock?.cancel();
    setState(() {
      _clock = null;
      _message = null;
      _move = null;
      _typed = '';
    });
  }

  void _start() {
    _clock?.cancel();
    setState(() {
      _score = 0;
      _wrong = 0;
      _message = null;
      _left = BoardDrillsScreen.roundSeconds;
      _next();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    });
  }

  void _tick() {
    setState(() {
      if (--_left > 0) return;
      _clock?.cancel();
      _clock = null;
      final record = _stats.finish(_drill!, _score);
      _good = true;
      _message =
          'Time! $_score right, $_wrong wrong.${record ? ' New best!' : ''}';
    });
  }

  void _next() {
    _typed = '';
    var s = _target;
    while (s == _target) {
      s = Square(_random.nextInt(64));
    }
    _target = s;
    if (_drill == Drill.move) _move = randomMoveQuestion(_random);
  }

  void _answer(bool right, String correction) {
    if (!_running) return;
    unawaited(
      Services.of(context).sound?.play(right ? Sfx.correct : Sfx.wrong),
    );
    setState(() {
      _good = right;
      if (right) {
        _score++;
        _message = 'Right';
      } else {
        _wrong++;
        _stats.miss(_drill == Drill.move ? _move!.$2.to : _target);
        _message = correction;
      }
      _next();
    });
  }

  void _clickSquare(Square s) {
    if (_drill != Drill.find) return;
    _answer(s == _target, 'That was ${s.name}. ${_target.name} is elsewhere.');
  }

  void _type(String c) {
    if (!_running || _drill != Drill.name) return;
    if ('abcdefgh'.contains(c)) {
      setState(() => _typed = c);
    } else if ('12345678'.contains(c) && _typed.isNotEmpty) {
      _answer('$_typed$c' == _target.name, 'It was ${_target.name}.');
    }
  }

  /// The answer can be typed while a round asks for a square's name; else
  /// Enter or Space starts one.
  Map<KeyCombo, VoidCallback?> _keys() => _running && _drill == Drill.name
      ? {
          for (final c in 'abcdefgh12345678'.split(''))
            KeyCombo.char(c): () => _type(c),
        }
      : onwardKeys(_drill == null || _running ? null : _start);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return Scaffold(
      body: SafeArea(
        child: Hotkeys(
          bindings: _keys,
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 760;
              final size = max(
                240.0,
                min(
                  wide ? c.maxWidth - 400 : c.maxWidth - 32,
                  wide ? c.maxHeight - 32 : c.maxHeight * 0.55,
                ),
              );
              final board = SizedBox.square(dimension: size, child: _board());
              final panel = _panel(theme, p, muted);
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          board,
                          const SizedBox(width: 24),
                          SizedBox(width: 320, child: panel),
                        ],
                      )
                    : Column(
                        children: [board, const SizedBox(height: 16), panel],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _board() {
    if (_drill == Drill.move && _move != null) {
      final (pos, _, san) = _move!;
      return ChessBoard(
        position: pos,
        orientation: _side,
        showCoordinates: false,
        onMove: _running
            ? (m) => _answer(pos.makeSan(m).$2 == san, 'That was not $san.')
            : null,
      );
    }
    final grid = _Grid(
      orientation: _side,
      // Studying shows every name; the drills give nothing away.
      labels: _drill == null,
      lit: _running && _drill == Drill.name ? _target : null,
      onTap: _clickSquare,
    );
    return _drill == null ? _Edges(orientation: _side, child: grid) : grid;
  }

  Widget _panel(ThemeData theme, PlyPalette p, TextStyle? muted) {
    final drill = _drill;
    final best = drill == null ? null : _stats.best[drill.name];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          drill?.label ?? 'Know the board',
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        // Desktop picks the page from the rail; narrow windows have no hover.
        if (MediaQuery.sizeOf(context).width < desktopWidth) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final Drill? d in [null, ...Drill.values])
                ChoiceChip(
                  label: Text(d?.label ?? 'Study'),
                  selected: drill == d,
                  onSelected: (_) => _page!.value = d,
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        SegmentedButton<Side>(
          segments: const [
            ButtonSegment(value: Side.white, label: Text('White side')),
            ButtonSegment(value: Side.black, label: Text('Black side')),
          ],
          selected: {_side},
          onSelectionChanged: (s) => setState(() => _side = s.first),
        ),
        const SizedBox(height: 14),
        if (drill == null)
          const _Notation()
        else ...[
          Text(drill.hint, style: muted),
          const SizedBox(height: 10),
          if (_running) ...[
            Text(
              'Time $_left · Right $_score · Wrong $_wrong',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _question(theme),
          ] else
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow),
              label: const Text(
                'Start ${BoardDrillsScreen.roundSeconds} second round',
              ),
            ),
          if (_message != null) ...[
            const SizedBox(height: 10),
            Text(
              _message!,
              style: theme.textTheme.titleSmall?.copyWith(
                color: _good
                    ? classColor(context, MoveClass.best)
                    : theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (best != null) Text('Your best round: $best', style: muted),
          if (_stats.weakest.isNotEmpty)
            Text('Most missed: ${_stats.weakest.join(', ')}', style: muted),
        ],
      ],
    );
  }

  Widget _question(ThemeData theme) {
    final big = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    switch (_drill!) {
      case Drill.find:
        return Text(_target.name, style: big);
      case Drill.move:
        final (pos, _, san) = _move!;
        final side = pos.turn == Side.white ? 'White' : 'Black';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$side to move'),
            Text(san, style: big),
          ],
        );
      case Drill.colour:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_target.name, style: big),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final light in [true, false]) ...[
                  OutlinedButton(
                    onPressed: () => _answer(
                      isLightSquare(_target) == light,
                      '${_target.name} is '
                      '${isLightSquare(_target) ? 'light' : 'dark'}.',
                    ),
                    child: Text(light ? 'Light' : 'Dark'),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ],
        );
      case Drill.name:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Type it or click: ${_typed.isEmpty ? 'letter first' : _typed}',
            ),
            for (final row in ['abcdefgh', '12345678'])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final c in row.split(''))
                      SizedBox(
                        width: 36,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () => _type(c),
                          child: Text(c),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
    }
  }
}

/// Rank numbers 1 to 8 down the left and file letters a to h along the
/// bottom, for the study board.
class _Edges extends StatelessWidget {
  const _Edges({required this.orientation, required this.child});
  final Side orientation;
  final Widget child;

  static const _band = 24.0;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final style = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: p.muted);
    final white = orientation == Side.white;
    Widget label(String text) => Expanded(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: style),
        ),
      ),
    );
    return Row(
      children: [
        SizedBox(
          width: _band,
          child: Column(
            children: [
              for (var row = 0; row < 8; row++)
                label('${white ? 8 - row : row + 1}'),
              const SizedBox(height: _band),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Expanded(child: child),
              SizedBox(
                height: _band,
                child: Row(
                  children: [
                    for (var col = 0; col < 8; col++)
                      label('abcdefgh'[white ? col : 7 - col]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An empty board whose squares can be clicked, lit and labelled.
class _Grid extends StatelessWidget {
  const _Grid({
    required this.orientation,
    required this.labels,
    required this.lit,
    required this.onTap,
  });

  final Side orientation;
  final bool labels;
  final Square? lit;
  final void Function(Square) onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<BoardTheme>();
    final light = colors?.light ?? BoardColors.light;
    final dark = colors?.dark ?? BoardColors.dark;
    final white = orientation == Side.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(controlRadius),
      child: Column(
        children: [
          for (var row = 0; row < 8; row++)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < 8; col++)
                    _square(
                      Square.fromCoords(
                        File(white ? col : 7 - col),
                        Rank(white ? 7 - row : row),
                      ),
                      light,
                      dark,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _square(Square s, Color light, Color dark) {
    final base = isLightSquare(s) ? light : dark;
    return Expanded(
      child: GestureDetector(
        key: ValueKey('square-${s.name}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onTap(s),
        child: ColoredBox(
          color: s == lit ? const Color(0xFFF2C94C) : base,
          child: labels
              ? Center(
                  child: Text(
                    s.name,
                    style: TextStyle(
                      color: contrastRatio(darkInk, base) >= 4.5
                          ? darkInk
                          : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// How squares and moves are written.
class _Notation extends StatelessWidget {
  const _Notation();

  static const _rows = [
    ('Columns (files)', 'a to h, from White\'s left to right.'),
    ('Rows (ranks)', '1 to 8, starting on White\'s side.'),
    ('A square', 'Column then row: e4. a1 is dark, h1 is light.'),
    ('Pieces', 'K king, Q queen, R rook, B bishop, N knight.'),
    ('Pawns', 'No letter: e4 means a pawn goes to e4.'),
    ('A move', 'Piece then square: Nf3 is a knight to f3.'),
    ('x', 'Takes: Bxc4, or exd5 for a pawn from the e column.'),
    ('+ and #', 'Check and checkmate.'),
    ('O-O, O-O-O', 'Castle short (king side) or long (queen side).'),
    ('=Q', 'Promotion: e8=Q makes a queen.'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (term, text) in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$term  ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: text),
                ],
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
      ],
    );
  }
}
