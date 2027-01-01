import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../training/coordinates.dart';
import '../training/training_controller.dart';
import 'logo.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

/// One section of the app: its tab number, icons and name.
typedef NavItem = ({int tab, IconData icon, IconData selected, String label});

/// The five sections, in the order they are listed.
const navSections = <NavItem>[
  (
    tab: todayTab,
    icon: Icons.today_outlined,
    selected: Icons.today,
    label: 'Today',
  ),
  (
    tab: analyzeTab,
    icon: Icons.grid_view_outlined,
    selected: Icons.grid_view_rounded,
    label: 'Analyze',
  ),
  (
    tab: trainingTab,
    icon: Icons.extension_outlined,
    selected: Icons.extension,
    label: 'Train',
  ),
  (
    tab: insightsTab,
    icon: Icons.insights_outlined,
    selected: Icons.insights,
    label: 'Insights',
  ),
  (
    tab: gamesTab,
    icon: Icons.view_list_outlined,
    selected: Icons.view_list,
    label: 'Games',
  ),
];

/// The menu of extras; it has no page of its own.
const NavItem navMore = (
  tab: -1,
  icon: Icons.more_horiz,
  selected: Icons.more_horiz,
  label: 'More',
);

/// Which section (or [navMore]) a tab is listed under.
int sectionOf(int tab) => switch (tab) {
  libraryTab || boardTab => navMore.tab,
  _ => tab,
};

/// A page listed in a section's menu: its name, whether it is on screen, and
/// what opening it does.
typedef PageEntry = (String label, bool current, VoidCallback open);

List<PageEntry> trainingPages(Services s) => [
  for (final page in TrainingPage.values)
    (
      page.label,
      s.tab.value == trainingTab && s.training.page.value == page,
      () => s.openTraining(page),
    ),
];

/// What More lists: the lessons and the board drills.
List<PageEntry> extraPages(Services s) => [
  ('Library', s.tab.value == libraryTab, () => s.openLibrary()),
  for (final Drill? page in [null, ...Drill.values])
    (
      page?.label ?? 'Study the board',
      s.tab.value == boardTab && s.drill.value == page,
      () => s.openBoard(page),
    ),
];

/// The rail's width: wider only when large text needs it for its labels.
double navRailWidth(BuildContext context) =>
    math.max(72, MediaQuery.textScalerOf(context).scale(46) + 20);

/// Desktop navigation: branding and the sections down the left edge, which
/// leaves the whole window height to the board. Extras and Settings sit
/// apart at the bottom.
class NavRail extends StatelessWidget {
  const NavRail({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final p = PlyPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([s.tab, s.training.page, s.drill]),
      builder: (context, _) {
        final tab = s.tab.value;
        Widget item(NavItem n) {
          Widget button(VoidCallback onTap) => _RailButton(
            item: n,
            selected: sectionOf(tab) == n.tab,
            onTap: onTap,
          );
          // Sections with pages of their own list them on hover.
          final entries = switch (n.tab) {
            trainingTab => trainingPages(s),
            _ when n == navMore => extraPages(s),
            _ => null,
          };
          void go() => n.tab == trainingTab ? s.openTraining() : s.go(n.tab);
          return entries == null
              ? button(go)
              : _HoverMenu(
                  entries: entries,
                  // More has no page of its own: pressing it lists them too.
                  child: (open) => button(n == navMore ? open : go),
                );
        }

        return Material(
          color: p.sidebar,
          child: SizedBox(
            width: navRailWidth(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Column(
                children: [
                  const Tooltip(message: 'kiv', child: KivMark(size: 28)),
                  const SizedBox(height: 14),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [for (final n in navSections) item(n)],
                      ),
                    ),
                  ),
                  item(navMore),
                  IconButton(
                    tooltip: 'Settings',
                    isSelected: tab == settingsTab,
                    style: IconButton.styleFrom(
                      backgroundColor: tab == settingsTab ? p.raised : null,
                    ),
                    onPressed: () => s.go(settingsTab),
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: const Icon(Icons.settings),
                  ),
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

  final List<PageEntry> entries;

  /// The button, given what opens the list.
  final Widget Function(VoidCallback open) child;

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
        backgroundColor: WidgetStatePropertyAll(p.menu),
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
        child: _hover(widget.child(_open)),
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
    final accent = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? p.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(controlRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(controlRadius),
            onTap: onTap,
            child: Container(
              width: double.infinity,
              foregroundDecoration: selected
                  ? BoxDecoration(
                      border: Border(left: BorderSide(color: accent, width: 3)),
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  children: [
                    Icon(
                      selected ? item.selected : item.icon,
                      color: selected ? accent : color,
                      size: 22,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.label,
                      maxLines: 1,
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
