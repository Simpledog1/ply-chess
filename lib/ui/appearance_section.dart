import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../storage/import_problem.dart';
import '../storage/piece_set_import.dart';
import '../storage/settings.dart';
import '../theme/custom_board.dart';
import '../theme/ply_theme.dart';
import 'board/chess_board.dart';
import 'services.dart';

/// Settings → Appearance: the board themes and piece sets, built-in and the
/// player's own.
class BoardAndPieces extends StatefulWidget {
  const BoardAndPieces({super.key});

  @override
  State<BoardAndPieces> createState() => _BoardAndPiecesState();
}

class _BoardAndPiecesState extends State<BoardAndPieces> {
  bool _busy = false;

  /// Runs an import; what goes wrong is said in a window, not only in passing.
  Future<void> _guard(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } on ImportProblem catch (e) {
      if (mounted) await _problem(e.message);
    } catch (_) {
      if (mounted) await _problem('This file can\'t be read.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _problem(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Not imported'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(message),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Future<void> _importBoard(Services s) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import a board theme',
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty) return;
    if ((await files.first.length() ?? 0) > maxBoardThemeBytes) {
      throw const ImportProblem('This file is too large for a board theme.');
    }
    final board = CustomBoard.parse(await files.first.readAsBytes());
    if (mounted) await _keepBoard(s, board);
  }

  Future<void> _keepBoard(Services s, CustomBoard board) async {
    final name = await showLookPreview(context, board: board, saving: true);
    if (name == null) return;
    final saved = await s.looks!.addBoard(board.copyWith(name: name));
    await s.settings.update((x) => x.customBoard = saved.id);
  }

  Future<void> _create(Services s) async {
    final style = s.settings.boardStyle;
    final from =
        s.looks!.board(s.settings.customBoard) ??
        CustomBoard(name: '', light: style.light, dark: style.dark);
    final board = await showDialog<CustomBoard>(
      context: context,
      builder: (_) => _ThemeEditor(from.copyWith(name: 'My board')),
    );
    if (board == null) return;
    final saved = await s.looks!.addBoard(board);
    await s.settings.update((x) => x.customBoard = saved.id);
  }

  Future<void> _importPieces(Services s, {required bool folder}) async {
    final PieceSet set;
    if (folder) {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: 'Choose the folder with the pieces',
      );
      if (path == null) return;
      set = await readPieceFolder(Directory(path));
    } else {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Import a piece set',
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (files.isEmpty) return;
      final f = files.first;
      if ((await f.length() ?? 0) > maxPieceSetBytes) {
        throw const ImportProblem('This zip is too large (over 20 MB).');
      }
      set = await readPieceZip(await f.readAsBytes(), f.name);
    }
    if (!mounted) return;
    final name = await showLookPreview(context, pieces: set, saving: true);
    if (name == null) return;
    final saved = await s.looks!.addPieceSet(
      PieceSet(name: name, art: set.art),
    );
    await s.settings.update((x) => x.pieceSet = saved.id);
  }

  Future<bool> _confirmDelete(String name) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete "$name"?'),
          content: const Text('It is removed from kiv for good.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = s.settings;
    final looks = s.looks;
    return ListenableBuilder(
      listenable: Listenable.merge([st, ?looks]),
      builder: (context, _) {
        final board = looks?.board(st.customBoard);
        final pieces = looks?.pieceSet(st.pieceSet);
        final theme = Theme.of(context);
        Widget row(List<Widget> cards) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Wrap(spacing: 10, runSpacing: 10, children: cards),
        );
        Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(text, style: theme.textTheme.titleSmall),
        );
        Widget buttons(List<Widget> all) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Wrap(spacing: 8, runSpacing: 8, children: all),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('Board'),
            row([
              for (final b in BoardStyle.values)
                _LookCard(
                  name: b.label,
                  kind: 'board',
                  selected: board == null && st.boardStyle == b,
                  onTap: () => st.update(
                    (x) => x
                      ..boardStyle = b
                      ..customBoard = null,
                  ),
                  child: _Squares(b.light, b.dark),
                ),
              for (final b in looks?.boards ?? const <CustomBoard>[])
                _LookCard(
                  name: b.name,
                  kind: 'board',
                  selected: board?.id == b.id,
                  onTap: () => st.update((x) => x.customBoard = b.id),
                  onPreview: () => showLookPreview(context, board: b),
                  onDelete: () => _guard(() async {
                    if (!await _confirmDelete(b.name)) return;
                    await looks!.deleteBoard(b);
                    if (st.customBoard == b.id) {
                      await st.update((x) => x.customBoard = null);
                    }
                  }),
                  child: _Squares(b.light, b.dark),
                ),
            ]),
            if (looks != null)
              buttons([
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _guard(() => _importBoard(s)),
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: const Text('Import board theme'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _guard(() => _create(s)),
                  icon: const Icon(Icons.palette_outlined, size: 18),
                  label: const Text('Create theme'),
                ),
              ]),
            label('Pieces'),
            row([
              for (final p in PieceStyle.values)
                _LookCard(
                  name: p.label,
                  kind: 'pieces',
                  selected: pieces == null && st.pieceStyle == p,
                  onTap: () => st.update(
                    (x) => x
                      ..pieceStyle = p
                      ..pieceSet = null,
                  ),
                  child: _TwoPieces(null, p),
                ),
              for (final p in looks?.pieceSets ?? const <PieceSet>[])
                _LookCard(
                  name: p.name,
                  kind: 'pieces',
                  selected: pieces?.id == p.id,
                  onTap: () => st.update((x) => x.pieceSet = p.id),
                  onPreview: () => showLookPreview(context, pieces: p),
                  onDelete: () => _guard(() async {
                    if (!await _confirmDelete(p.name)) return;
                    await looks!.deletePieceSet(p);
                    if (st.pieceSet == p.id) {
                      await st.update((x) => x.pieceSet = null);
                    }
                  }),
                  child: _TwoPieces(p),
                ),
            ]),
            if (looks != null)
              buttons([
                // A folder can't be read directly on Android.
                if (Platform.isAndroid)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _guard(() => _importPieces(s, folder: false)),
                    icon: const Icon(Icons.folder_zip_outlined, size: 18),
                    label: const Text('Import piece set'),
                  )
                else
                  MenuAnchor(
                    menuChildren: [
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.folder_outlined),
                        onPressed: () =>
                            _guard(() => _importPieces(s, folder: true)),
                        child: const Text('From a folder…'),
                      ),
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.folder_zip_outlined),
                        onPressed: () =>
                            _guard(() => _importPieces(s, folder: false)),
                        child: const Text('From a .zip file…'),
                      ),
                    ],
                    builder: (context, menu, _) => OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => menu.isOpen ? menu.close() : menu.open(),
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      label: Text(_busy ? 'Working…' : 'Import piece set'),
                    ),
                  ),
              ]),
          ],
        );
      },
    );
  }
}

/// One theme or set to choose. The player's own have a menu.
class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.name,
    required this.kind,
    required this.selected,
    required this.onTap,
    required this.child,
    this.onPreview,
    this.onDelete,
  });
  final String name, kind;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onPreview, onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '$name $kind',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              child,
              const SizedBox(height: 4),
              if (onDelete == null)
                text
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 72),
                      child: text,
                    ),
                    MenuAnchor(
                      menuChildren: [
                        MenuItemButton(
                          onPressed: onPreview,
                          child: const Text('Preview'),
                        ),
                        MenuItemButton(
                          onPressed: onDelete,
                          child: const Text('Delete'),
                        ),
                      ],
                      builder: (context, menu, _) => Tooltip(
                        message: 'Options for $name',
                        child: InkResponse(
                          radius: 14,
                          onTap: () => menu.isOpen ? menu.close() : menu.open(),
                          child: const Padding(
                            padding: EdgeInsets.only(left: 2),
                            child: Icon(Icons.more_vert, size: 16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Squares extends StatelessWidget {
  const _Squares(this.light, this.dark);
  final Color light, dark;

  @override
  Widget build(BuildContext context) {
    Widget cell(Color c) => Container(width: 28, height: 28, color: c);
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [cell(light), cell(dark)],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [cell(dark), cell(light)],
        ),
      ],
    );
  }
}

/// Two pieces of a set on the board in use.
class _TwoPieces extends StatelessWidget {
  const _TwoPieces(this.set, [this.style = PieceStyle.cburnett]);
  final PieceSet? set;
  final PieceStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final board =
        theme.extension<BoardTheme>() ??
        const BoardTheme(BoardColors.light, BoardColors.dark);
    Widget cell(Color c, Side side, Role role) => ColoredBox(
      color: c,
      child: ExcludeSemantics(
        child: PieceImage(Piece(color: side, role: role), size: 42),
      ),
    );
    return Theme(
      data: withBoardLook(theme, board, set, style),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          cell(board.dark, Side.white, Role.knight),
          cell(board.light, Side.black, Role.queen),
        ],
      ),
    );
  }
}

/// White has just given check, so that every highlight can be seen.
final _previewPosition = Chess.fromSetup(
  Setup.parseFen('rnbq1bnr/ppppkppp/8/4Q3/4P3/8/PPPP1PPP/RNB1KBNR b KQ - 0 3'),
);

/// A board in the given look; what is not given stays as it is in use.
class _PreviewBoard extends StatelessWidget {
  const _PreviewBoard({this.board, this.pieces});
  final CustomBoard? board;
  final PieceSet? pieces;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inUse = theme.extension<PieceTheme>();
    return Theme(
      data: withBoardLook(
        theme,
        board?.theme ??
            theme.extension<BoardTheme>() ??
            const BoardTheme(BoardColors.light, BoardColors.dark),
        pieces ?? inUse?.set,
        inUse?.style ?? PieceStyle.cburnett,
      ),
      child: IgnorePointer(
        child: ChessBoard(
          position: _previewPosition,
          orientation: Side.white,
          lastMove: (Square.h5, Square.e5),
          selected: Square.g1,
        ),
      ),
    );
  }
}

/// Shows a look on a board. When [saving], the player can name it first; the
/// name comes back when they keep it, and null when they don't.
Future<String?> showLookPreview(
  BuildContext context, {
  CustomBoard? board,
  PieceSet? pieces,
  bool saving = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PreviewDialog(board: board, pieces: pieces, saving: saving),
);

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({this.board, this.pieces, required this.saving});
  final CustomBoard? board;
  final PieceSet? pieces;
  final bool saving;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  late final _name = TextEditingController(
    text: widget.board?.name ?? widget.pieces!.name,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = cleanName(_name.text);
    return AlertDialog(
      title: Text(widget.saving ? 'Preview' : name),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PreviewBoard(board: widget.board, pieces: widget.pieces),
              if (widget.pieces?.mayLookDifferent ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(
                    'Some of these SVG files use style sheets, which kiv '
                    'can\'t draw. If the colours look wrong, use a PNG version.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (widget.saving) ...[
                const SizedBox(height: Space.md),
                TextField(
                  controller: _name,
                  maxLength: 40,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    counterText: '',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: widget.saving
          ? [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: name.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(name),
                child: const Text('Save and use'),
              ),
            ]
          : [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
    );
  }
}

enum _Part {
  light('Light squares'),
  dark('Dark squares'),
  lastMove('Last move'),
  selected('Selected'),
  check('Check');

  const _Part(this.label);
  final String label;

  /// Highlights let the square show through.
  bool get seeThrough => this == lastMove || this == selected;
}

/// Makes a board theme with sliders or typed colours.
class _ThemeEditor extends StatefulWidget {
  const _ThemeEditor(this.from);
  final CustomBoard from;

  @override
  State<_ThemeEditor> createState() => _ThemeEditorState();
}

class _ThemeEditorState extends State<_ThemeEditor> {
  late final _name = TextEditingController(text: widget.from.name);
  late final _hex = TextEditingController(text: hexOf(_color));
  late final _touched = {
    if (widget.from.lastMove != null) _Part.lastMove,
    if (widget.from.selected != null) _Part.selected,
    if (widget.from.check != null) _Part.check,
  };

  // Hue and saturation are kept apart from the colour: grey and black have
  // none, and the sliders would jump back to 0.
  late final _colors = {
    _Part.light: HSVColor.fromColor(widget.from.theme.light),
    _Part.dark: HSVColor.fromColor(widget.from.theme.dark),
    _Part.lastMove: HSVColor.fromColor(widget.from.theme.lastMove),
    _Part.selected: HSVColor.fromColor(widget.from.theme.selected),
    _Part.check: HSVColor.fromColor(widget.from.theme.check),
  };
  _Part _part = _Part.light;

  Color get _color => _colors[_part]!.toColor();

  @override
  void dispose() {
    _name.dispose();
    _hex.dispose();
    super.dispose();
  }

  void _set(HSVColor c, {bool typed = false}) => setState(() {
    _colors[_part] = _part.seeThrough ? c : c.withAlpha(1);
    _touched.add(_part);
    if (!typed) _hex.text = hexOf(_color);
  });

  CustomBoard get _board {
    Color? own(_Part p) => _touched.contains(p) ? _colors[p]!.toColor() : null;
    return CustomBoard(
      name: cleanName(_name.text),
      light: _colors[_Part.light]!.toColor(),
      dark: _colors[_Part.dark]!.toColor(),
      lastMove: own(_Part.lastMove),
      selected: own(_Part.selected),
      check: own(_Part.check),
    );
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    final c = _colors[_part]!;
    final typed = parseHexColor(_hex.text);
    Widget slider(
      String label,
      double value,
      double max,
      HSVColor Function(double) to,
    ) => Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            semanticFormatterCallback: (v) =>
                '$label ${(v / max * 100).round()}%',
            onChanged: (v) => _set(to(v)),
          ),
        ),
      ],
    );
    return AlertDialog(
      title: const Text('Create theme'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: SizedBox(width: 260, child: _PreviewBoard(board: board)),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in _Part.values)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: _colors[p]!.toColor(),
                      ),
                      showCheckmark: false,
                      label: Text(p.label),
                      selected: p == _part,
                      onSelected: (_) => setState(() {
                        _part = p;
                        _hex.text = hexOf(_color);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              slider('Hue', c.hue, 360, (v) => c.withHue(v)),
              slider('Saturation', c.saturation, 1, (v) => c.withSaturation(v)),
              slider('Brightness', c.value, 1, (v) => c.withValue(v)),
              if (_part.seeThrough)
                slider('Strength', c.alpha, 1, (v) => c.withAlpha(v)),
              const SizedBox(height: Space.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: _hex,
                      decoration: InputDecoration(
                        labelText: 'Hex colour',
                        errorText: typed == null ? 'Like #4F7FA3' : null,
                      ),
                      onChanged: (v) {
                        final typed = parseHexColor(
                          v,
                          alpha: (c.alpha * 255).round(),
                        );
                        typed == null
                            ? setState(() {})
                            : _set(HSVColor.fromColor(typed), typed: true);
                      },
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: TextField(
                      controller: _name,
                      maxLength: 40,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: board.name.isEmpty || typed == null
              ? null
              : () => Navigator.of(context).pop(board),
          child: const Text('Save and use'),
        ),
      ],
    );
  }
}
