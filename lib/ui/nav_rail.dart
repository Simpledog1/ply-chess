import 'package:dartchess/dartchess.dart' show Piece, Role, Side;
import 'package:flutter/material.dart';

import 'board/chess_board.dart';
import 'services.dart';
import 'theme.dart';

/// One section of the app: its tab index, icons and name.
typedef NavItem = (int tab, IconData icon, IconData selected, String label);

const navRailWidth = 104.0;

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
    final theme = Theme.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: s.tab,
      builder: (context, tab, _) {
        Widget item(NavItem n) => _RailButton(
          item: n,
          selected: tab == n.$1,
          onTap: () => s.tab.value = n.$1,
        );
        return Material(
          color: p.panel,
          child: SizedBox(
            width: navRailWidth,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PieceImage(
                          const Piece(color: Side.white, role: Role.pawn),
                          size: 30,
                        ),
                        Text(
                          'Ply',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Every move teaches.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: p.muted,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(children: [for (final n in items) item(n)]),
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
          color: selected ? p.panelHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  children: [
                    Icon(
                      selected ? item.$3 : item.$2,
                      color: selected ? theme.colorScheme.primary : p.muted,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.$4,
                      style: theme.textTheme.labelMedium?.copyWith(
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
