import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../library/lessons.dart' show libraryShelves;
import '../training/coordinates.dart';
import '../training/training_controller.dart';
import 'logo.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

/// One section of the app: its tab index, icons and name.
typedef NavItem = (int tab, IconData icon, IconData selected, String label);

const navRailWidth = 72.0;

/// Desktop navigation: branding and the sections down the left edge, which
/// leaves the whole window height to the board.
class NavRail extends StatelessWidget {
  const NavRail({super.key, required this.items, required this.footer});

  /// Sections from the top, and those pinned to the bottom.
  final List<NavItem> items;
  final List<NavItem> footer;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final p = PlyPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        s.tab,
        s.training.page,
        s.drill,
        s.libraryPage,
      ]),
      builder: (context, _) {
        final tab = s.tab.value;
        Widget item(NavItem n) {
          final button = _RailButton(
            item: n,
            selected: tab == n.$1,
            onTap: switch (n.$1) {
              trainingTab => s.openTraining,
              boardTab => s.openBoard,
              libraryTab => s.openLibrary,
              _ => () => s.go(n.$1),
            },
          );
          // Sections with pages of their own list them on hover.
          final entries = switch (n.$1) {
            trainingTab => [
              for (final page in TrainingPage.values)
                (
                  page.label,
                  tab == trainingTab && s.training.page.value == page,
                  () => s.openTraining(page),
                ),
            ],
            boardTab => [
              for (final Drill? page in [null, ...Drill.values])
                (
                  page?.label ?? 'Study',
                  tab == boardTab && s.drill.value == page,
                  () => s.openBoard(page),
                ),
            ],
            libraryTab => [
              for (final String? page in [null, ...libraryShelves])
                (
                  page ?? 'All lessons',
                  tab == libraryTab && s.libraryPage.value == page,
                  () => s.openLibrary(page),
                ),
            ],
            _ => null,
          };
          return entries == null
              ? button
              : _HoverMenu(entries: entries, child: button);
        }

        return Material(
          color: p.panel,
          child: SizedBox(
            width: navRailWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Column(
                children: [
                  Tooltip(
                    message: 'Ply',
                    child: PlyMark(size: 28, tight: true, color: p.muted),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final (i, n) in items.indexed) ...[
                            // Groups: play, then practice, then your games.
                            if (i == 1 || i == 3) const Divider(height: 9),
                            item(n),
                          ],
                        ],
                      ),
                    ),
                  ),
                  for (final n in footer) item(n),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens a list of pages beside [child] while the pointer is over it, or with
/// the right arrow key.
class _HoverMenu extends StatefulWidget {
  const _HoverMenu({required this.entries, required this.child});

  /// Label, whether it is the page on screen, and what opening it does.
  final List<(String, bool, VoidCallback)> entries;
  final Widget child;

  @override
  State<_HoverMenu> createState() => _HoverMenuState();
}

class _HoverMenuState extends State<_HoverMenu> {
  final _menu = MenuController();
  final _first = FocusNode();
  Timer? _closing;

  void _open() {
    _closing?.cancel();
    if (!_menu.isOpen) _menu.open();
  }

  /// A short delay lets the pointer cross from the button to the list.
  void _leave() {
    _closing?.cancel();
    _closing = Timer(const Duration(milliseconds: 150), () {
      if (_menu.isOpen) _menu.close();
    });
  }

  @override
  void dispose() {
    _closing?.cancel();
    _first.dispose();
    super.dispose();
  }

  Widget _hover(Widget child) => MouseRegion(
    onEnter: (_) => _open(),
    onExit: (_) => _leave(),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(8, 0),
      style: MenuStyle(
        alignment: AlignmentDirectional.topEnd,
        backgroundColor: WidgetStatePropertyAll(p.raised),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      menuChildren: [
        for (final (i, (label, current, open)) in widget.entries.indexed)
          _hover(
            MenuItemButton(
              focusNode: i == 0 ? _first : null,
              onPressed: open,
              style: MenuItemButton.styleFrom(
                minimumSize: const Size(190, 44),
                foregroundColor: current ? p.text : p.muted,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              child: Text(label),
            ),
          ),
      ],
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            _open();
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _first.requestFocus(),
            );
          },
        },
        child: _hover(widget.child),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    final color = selected ? p.text : p.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? p.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(controlRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(controlRadius),
            onTap: onTap,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  children: [
                    Icon(selected ? item.$3 : item.$2, color: color, size: 22),
                    const SizedBox(height: 2),
                    Text(
                      item.$4,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
