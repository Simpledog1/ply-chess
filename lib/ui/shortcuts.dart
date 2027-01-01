/// Keyboard shortcuts: one place that decides which key does what, so that a
/// key never works while typing, on a hidden screen or twice at once.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ply_theme.dart';

/// Digits, on the top row and on a number pad alike.
const _digits = [
  (
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.numpad1,
    PhysicalKeyboardKey.digit1,
  ),
  (
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.numpad2,
    PhysicalKeyboardKey.digit2,
  ),
  (
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.numpad3,
    PhysicalKeyboardKey.digit3,
  ),
  (
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.numpad4,
    PhysicalKeyboardKey.digit4,
  ),
  (
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.numpad5,
    PhysicalKeyboardKey.digit5,
  ),
];

/// A key with its modifiers, which must match exactly.
class KeyCombo {
  const KeyCombo(
    this._key, {
    this.shift = false,
    this.control = false,
    this.alt = false,
    this.repeat = false,
  }) : _digit = null,
       _char = null;

  /// The digit [n] (1 to 5), whatever the keyboard has it on. With Num Lock
  /// off a number pad sends arrows, Home and End, which stay just that.
  const KeyCombo.digit(int n, {this.alt = false})
    : _digit = n,
      _key = null,
      _char = null,
      shift = false,
      control = false,
      repeat = false;

  /// The key that types [char] on this keyboard layout.
  const KeyCombo.char(String char)
    : _char = char,
      _key = null,
      _digit = null,
      shift = false,
      control = false,
      alt = false,
      repeat = false;

  final LogicalKeyboardKey? _key;
  final int? _digit;
  final String? _char;
  final bool shift, control, alt;

  /// Goes on while the key is held.
  final bool repeat;

  bool matches(KeyEvent e) {
    if (e is! KeyDownEvent && !(repeat && e is KeyRepeatEvent)) return false;
    final k = HardwareKeyboard.instance;
    if (k.isMetaPressed || k.isControlPressed != control) return false;
    if (k.isAltPressed != alt) return false;
    if (_char != null) return e.character?.toLowerCase() == _char;
    if (_digit case final n?) {
      final (top, pad, physical) = _digits[n - 1];
      // Some layouts need Shift to type a digit, others for its symbol.
      return e.logicalKey == top ||
          e.logicalKey == pad ||
          (e.physicalKey == physical && !k.isShiftPressed);
    }
    final key = e.logicalKey == LogicalKeyboardKey.numpadEnter
        ? LogicalKeyboardKey.enter
        : e.logicalKey;
    return key == _key && k.isShiftPressed == shift;
  }
}

/// "Go on": Enter (also on the number pad) or Space.
Map<KeyCombo, VoidCallback?> onwardKeys(VoidCallback? onward) => {
  const KeyCombo(LogicalKeyboardKey.enter): onward,
  const KeyCombo(LogicalKeyboardKey.space): onward,
};

const retryKey = KeyCombo(LogicalKeyboardKey.keyR);
const hintKey = KeyCombo(LogicalKeyboardKey.keyH);

/// True while the cursor is in a text field, where keys are for typing.
bool isTyping() {
  final focus = FocusManager.instance.primaryFocus?.context;
  return focus != null &&
      (focus.widget is EditableText ||
          focus.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// Keys that work while [child] is on screen. [bindings] is asked at each key
/// press; a key without an action is left to whoever comes next. Where two
/// widgets want the same key, the one that appeared last gets it.
class Hotkeys extends StatefulWidget {
  const Hotkeys({super.key, required this.bindings, required this.child});

  final Map<KeyCombo, VoidCallback?> Function() bindings;
  final Widget child;

  @override
  State<Hotkeys> createState() => _HotkeysState();
}

class _HotkeysState extends State<Hotkeys> {
  static final _all = <_HotkeysState>[];

  /// Before the focused widget sees the key, so it is not used twice.
  static KeyEventResult _onKey(KeyEvent e) {
    if (e is KeyUpEvent || isTyping()) return KeyEventResult.ignored;
    // A button chosen with Tab is pressed by Enter and Space as always.
    final press =
        e.logicalKey == LogicalKeyboardKey.space ||
        e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (press &&
        focus != null &&
        Actions.maybeFind<ActivateIntent>(focus) != null) {
      return KeyEventResult.ignored;
    }
    for (final s in _all.reversed.toList()) {
      if (!s._active) continue;
      for (final b in s.widget.bindings().entries) {
        if (b.value == null || !b.key.matches(e)) continue;
        b.value!();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// On the front page, in the section on screen and not covered.
  bool get _active =>
      mounted &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      Visibility.of(context) &&
      !(context.dependOnInheritedWidgetOfExactType<HotkeysCovered>()?.covered ??
          false);

  @override
  void initState() {
    super.initState();
    if (_all.isEmpty) FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    _all.add(this);
  }

  @override
  void dispose() {
    _all.remove(this);
    if (_all.isEmpty) FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Turns the keys of [child] off while something is drawn over it.
class HotkeysCovered extends InheritedWidget {
  const HotkeysCovered({
    super.key,
    required this.covered,
    required super.child,
  });
  final bool covered;

  @override
  bool updateShouldNotify(HotkeysCovered old) => old.covered != covered;
}

/// What the `?` window lists: each group's keys (alternatives, each a chord)
/// and what they do.
const shortcutGroups = <(String, List<(List<String>, String)>)>[
  (
    'Anywhere',
    [
      (['1', '2', '3', '4', '5'], 'Today, Analyze, Train, Insights, Games'),
      (['Alt + 1–5'], 'The same, also where digits are typed'),
      ([',', 'Ctrl + ,'], 'Settings'),
      (['?'], 'This window'),
      (['Esc'], 'Close a window or go back'),
    ],
  ),
  (
    'Analyze',
    [
      (['←', 'A', 'H'], 'Previous move'),
      (['→', 'D', 'L'], 'Next move'),
      (['↑', 'Home', 'Shift + ←'], 'Start of the game'),
      (['↓', 'End', 'Shift + →'], 'End of the game'),
      (['F'], 'Flip the board'),
      (['Space', 'E'], 'Engine on or off'),
      (['P'], 'Play the game through, or pause'),
      (['T'], 'Show the threat'),
      (['Backspace'], 'Take back a move you tried'),
    ],
  ),
  (
    'Training',
    [
      (['Enter', 'Space'], 'Start, continue or next'),
      (['R'], 'Try again or reset the position'),
      (['H'], 'Hint'),
    ],
  ),
];

/// The list of shortcuts. Esc, `?` or a click beside it closes it.
Future<void> showShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _ShortcutsDialog(),
);

class _ShortcutsDialog extends StatelessWidget {
  const _ShortcutsDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    return Hotkeys(
      bindings: () => {
        const KeyCombo.char('?'): () => Navigator.of(context).pop(),
      },
      child: Dialog(
        backgroundColor: p.panel,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Keyboard shortcuts',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close (Esc)',
                      autofocus: true,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (title, keys) in shortcutGroups) ...[
                        const SizedBox(height: Space.md),
                        Text(
                          title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: Space.xs),
                        for (final (caps, text) in keys)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: [for (final c in caps) _Cap(c)],
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  flex: 6,
                                  child: Text(
                                    text,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A key as it looks on the keyboard.
class _Cap extends StatelessWidget {
  const _Cap(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: p.raised,
        border: Border.all(color: p.edge),
        borderRadius: BorderRadius.circular(controlRadius),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.text),
      ),
    );
  }
}
