import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/review.dart';

/// Windows at least this wide get the three-column desktop layout.
const desktopWidth = 1000.0;

/// The accent for main buttons, switches and the chosen tab: a muted emerald,
/// bluer than the green of a good move.
const accentDark = Color(0xFF3FA37C);
const accentLight = Color(0xFF1B6F52);

/// Spacing scale.
abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0;
}

/// Corner radii: controls and chips, then panels and dialogs.
const controlRadius = 4.0;
const panelRadius = 6.0;

/// Digits of equal width, so evaluations and counts never shift.
const tabularFigures = [FontFeature.tabularFigures()];

/// Three flat surfaces, two text colours and one hairline.
class PlyPalette extends ThemeExtension<PlyPalette> {
  const PlyPalette({
    required this.background,
    required this.panel,
    required this.raised,
    required this.line,
    required this.text,
    required this.muted,
  });

  final Color background; // canvas
  final Color panel; // side panel, rail, dialogs
  final Color raised; // hover, selection, buttons, menus
  final Color line; // hairline dividers
  final Color text;
  final Color muted;

  static const dark = PlyPalette(
    background: Color(0xFF161512),
    panel: Color(0xFF1F1E1B),
    raised: Color(0xFF2A2925),
    line: Color(0x14FFFFFF),
    text: Color(0xFFECEAE6),
    muted: Color(0xFFA8A399),
  );

  static const light = PlyPalette(
    background: Color(0xFFE9E6E0),
    panel: Color(0xFFFFFFFF),
    raised: Color(0xFFDDD9D1),
    line: Color(0x29000000),
    text: Color(0xFF1C1B18),
    muted: Color(0xFF5A564D),
  );

  /// A control's outline: stronger than [line], so inputs and segments keep
  /// a crisp edge on light surfaces.
  Color get edge =>
      background.computeLuminance() > 0.5 ? const Color(0x59000000) : line;

  /// A side panel or page section: flat, with a hairline edge.
  BoxDecoration panelBox({Color? accent}) => _box(panel, accent);

  /// A block raised inside a panel.
  BoxDecoration cardBox({Color? accent}) => _box(raised, accent);

  /// [accent] marks the box with a thin left bar.
  BoxDecoration _box(Color color, Color? accent) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(panelRadius),
    border: accent == null
        ? Border.all(color: line)
        : AccentBorder(line, accent),
  );

  static PlyPalette of(BuildContext context) {
    final t = Theme.of(context);
    return t.extension<PlyPalette>() ??
        (t.brightness == Brightness.dark ? dark : light);
  }

  @override
  PlyPalette copyWith() => this;

  @override
  PlyPalette lerp(PlyPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return PlyPalette(
      background: mix(background, other.background),
      panel: mix(panel, other.panel),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
    );
  }
}

/// A hairline all round with a thin [accent] bar down the left edge. (A plain
/// [Border] cannot have two colours and round corners.)
class AccentBorder extends Border {
  AccentBorder(Color line, this.accent)
    : super.fromBorderSide(BorderSide(color: line));
  final Color accent;

  static const _bar = 3.0;

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.fromLTRB(_bar, 1, 1, 1);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    super.paint(
      canvas,
      rect,
      textDirection: textDirection,
      shape: shape,
      borderRadius: borderRadius,
    );
    canvas.save();
    canvas.clipRRect((borderRadius ?? BorderRadius.zero).toRRect(rect));
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, _bar, rect.height),
      Paint()..color = accent,
    );
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      super == other && other is AccentBorder && other.accent == accent;

  @override
  int get hashCode => Object.hash(super.hashCode, accent);
}

/// The chosen board colours, read by [ChessBoard].
class BoardTheme extends ThemeExtension<BoardTheme> {
  const BoardTheme(this.light, this.dark);
  final Color light;
  final Color dark;

  @override
  BoardTheme copyWith({Color? light, Color? dark}) =>
      BoardTheme(light ?? this.light, dark ?? this.dark);

  @override
  BoardTheme lerp(BoardTheme? other, double t) => other == null
      ? this
      : BoardTheme(
          Color.lerp(light, other.light, t)!,
          Color.lerp(dark, other.dark, t)!,
        );
}

/// Type scale: 11 labels, 12 meta, 13 moves and body, 14 names, 20 figures.
TextTheme _textTheme(TextTheme base) {
  TextStyle style(
    TextStyle? from,
    double size, [
    FontWeight weight = FontWeight.w400,
  ]) => from!.copyWith(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: 0,
    fontFeatures: tabularFigures,
  );
  return base.copyWith(
    headlineSmall: style(base.headlineSmall, 20, FontWeight.w600),
    titleLarge: style(base.titleLarge, 20, FontWeight.w600),
    titleMedium: style(base.titleMedium, 14, FontWeight.w600),
    titleSmall: style(base.titleSmall, 13, FontWeight.w600),
    bodyLarge: style(base.bodyLarge, 14),
    bodyMedium: style(base.bodyMedium, 13),
    bodySmall: style(base.bodySmall, 12).copyWith(height: 1.35),
    labelLarge: style(base.labelLarge, 13, FontWeight.w600),
    labelMedium: style(base.labelMedium, 12, FontWeight.w500),
    labelSmall: style(base.labelSmall, 11, FontWeight.w500),
  );
}

ThemeData plyTheme(
  Brightness b, [
  BoardTheme board = const BoardTheme(BoardColors.light, BoardColors.dark),
]) {
  final p = b == Brightness.dark ? PlyPalette.dark : PlyPalette.light;
  final accent = b == Brightness.dark ? accentDark : accentLight;
  final onAccent = b == Brightness.dark ? p.background : Colors.white;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: b,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        primary: accent,
        onPrimary: onAccent,
        primaryContainer: accent,
        onPrimaryContainer: onAccent,
        surface: p.background,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        surfaceContainerLowest: p.background,
        surfaceContainerLow: p.panel,
        surfaceContainer: p.panel,
        surfaceContainerHigh: p.raised,
        surfaceContainerHighest: p.raised,
        secondaryContainer: p.raised,
        onSecondaryContainer: p.text,
        outline: p.line,
        outlineVariant: p.line,
      );
  final control = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(controlRadius),
  );
  final surface = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(panelRadius),
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Roboto',
    extensions: [board, p],
    scaffoldBackgroundColor: p.background,
    visualDensity: VisualDensity.compact,
    textTheme: _textTheme(
      ThemeData(brightness: b, useMaterial3: true).textTheme,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: control,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: control,
        foregroundColor: p.text,
        side: BorderSide(color: p.edge),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      // Quiet: only the main action of a card wears the accent.
      style: TextButton.styleFrom(shape: control, foregroundColor: p.muted),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: control, iconSize: 20),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: b == Brightness.dark
          ? SegmentedButton.styleFrom(
              shape: control,
              side: BorderSide(color: p.line),
            )
          : ButtonStyle(
              shape: WidgetStatePropertyAll(control),
              // A darker track, and a white pill with a dark edge for the
              // chosen segment.
              backgroundColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.selected) ? p.panel : p.raised,
              ),
              foregroundColor: WidgetStatePropertyAll(p.text),
              side: WidgetStateProperty.resolveWith(
                (s) => BorderSide(
                  color: s.contains(WidgetState.selected)
                      ? p.text.withValues(alpha: 0.7)
                      : p.edge,
                ),
              ),
            ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      textStyle: TextStyle(color: p.text, fontSize: 12),
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: p.line),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(color: p.raised, shape: surface),
    scrollbarTheme: const ScrollbarThemeData(
      thickness: WidgetStatePropertyAll(6),
      radius: Radius.circular(3),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearTrackColor: p.raised,
      linearMinHeight: 2,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      centerTitle: false,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: p.panel,
      margin: EdgeInsets.zero,
      shape: surface.copyWith(side: BorderSide(color: p.line)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.panel,
      indicatorColor: p.raised,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? accent : p.muted,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.panel, shape: surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.panel),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.raised,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        borderSide: b == Brightness.dark
            ? BorderSide.none
            : BorderSide(color: p.edge),
      ),
      focusedBorder: b == Brightness.dark
          ? null
          : OutlineInputBorder(
              borderRadius: BorderRadius.circular(controlRadius),
              borderSide: BorderSide(color: p.text, width: 1.5),
            ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : p.raised,
      ),
      // Light: an off switch keeps an edge, so it is not lost on the page.
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => b == Brightness.light && !s.contains(WidgetState.selected)
            ? p.edge
            : Colors.transparent,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? onAccent : p.muted,
      ),
    ),
    sliderTheme: b == Brightness.light
        ? SliderThemeData(
            inactiveTrackColor: const Color(0xFFC4C0B7),
            inactiveTickMarkColor: p.muted.withValues(alpha: 0.5),
          )
        : null,
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
  );
}

class BoardColors {
  // Slate-blue squares after the references, lightened so the black
  // Cburnett pieces keep enough contrast on dark squares.
  static const light = Color(0xFF9DB1BE);
  static const dark = Color(0xFF5E7889);
  static const lastMove = Color(0x66E5C14A);
  static const selected = Color(0x804F7BEA);
  static const dot = Color(0x59101820);
  static const arrow = Color(0xD94F7BEA);
  static const check = Color(0xFFE53935);

  /// Arrows and circles drawn by hand: plain, Shift, Alt and Ctrl.
  static const shapeGreen = Color(0xFF7FA650);
  static const shapeRed = Color(0xFFD0514B);
  static const shapeBlue = Color(0xFF5B87AD);
  static const shapeYellow = Color(0xFFD9AE3A);
}

/// Classification colours, desaturated, used for badges and symbols.
Color classColor(MoveClass c) => switch (c) {
  MoveClass.brilliant => const Color(0xFF2F9E99),
  MoveClass.critical => const Color(0xFF5B87AD),
  MoveClass.best => const Color(0xFF7FA650),
  MoveClass.excellent => const Color(0xFF93AF5C),
  MoveClass.good => const Color(0xFF859D92),
  MoveClass.theory => const Color(0xFFB8946C),
  MoveClass.inaccuracy => const Color(0xFFD9AE3A),
  MoveClass.mistake => const Color(0xFFD8843F),
  MoveClass.blunder => const Color(0xFFD0514B),
  MoveClass.forced => const Color(0xFF888D93),
};

/// WCAG contrast ratio of two colours.
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// [color] darkened until it has at least [min] contrast on [surface].
Color darkenFor(Color color, Color surface, {double min = 4.5}) {
  var out = color;
  for (var t = 0.0; t <= 1 && contrastRatio(out, surface) < min; t += 0.05) {
    out = Color.lerp(color, Colors.black, t)!;
  }
  return out;
}

/// [classColor] for text: on light surfaces darkened until it reads at 4.5:1
/// even on the raised surface (the hardest one). Dark mode keeps the colour.
Color classInk(BuildContext context, MoveClass c) =>
    Theme.of(context).brightness == Brightness.dark
    ? classColor(c)
    : darkenFor(classColor(c), PlyPalette.light.raised);

/// A badge's fill and the colour of the symbol on it. Dark mode keeps the
/// colour with a white symbol. On light surfaces the symbol is dark when the
/// colour is light enough for it, else the fill is darkened under a white one,
/// so the symbol is always at least 4.5:1.
(Color, Color) badgeColors(BuildContext context, Color fill) {
  if (Theme.of(context).brightness == Brightness.dark) {
    return (fill, Colors.white);
  }
  const ink = Color(0xFF1C1B18);
  if (contrastRatio(ink, fill) >= 4.5) return (fill, ink);
  var out = fill;
  for (
    var t = 0.0;
    t <= 1 && contrastRatio(Colors.white, out) < 4.5;
    t += 0.05
  ) {
    out = Color.lerp(fill, Colors.black, t)!;
  }
  return (out, Colors.white);
}

String classSymbol(MoveClass c) => switch (c) {
  MoveClass.brilliant => '!!',
  MoveClass.critical => '!',
  MoveClass.inaccuracy => '?!',
  MoveClass.mistake => '?',
  MoveClass.blunder => '??',
  _ => '',
};

IconData? classIcon(MoveClass c) => switch (c) {
  MoveClass.best => Icons.star_rounded,
  MoveClass.excellent => Icons.thumb_up_alt_rounded,
  MoveClass.good => Icons.check_rounded,
  MoveClass.theory => Icons.menu_book_rounded,
  MoveClass.forced => Icons.arrow_forward_rounded,
  _ => null,
};

/// Round badge for a classification (symbol or icon on its colour).
class ClassBadge extends StatelessWidget {
  const ClassBadge(this.cls, {super.key, this.size = 20});
  final MoveClass cls;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = classIcon(cls);
    final (fill, glyph) = badgeColors(context, classColor(cls));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, color: glyph, size: size * 0.7)
          : Text(
              classSymbol(cls),
              style: TextStyle(
                color: glyph,
                fontWeight: FontWeight.w800,
                fontSize: size * 0.5,
                height: 1,
              ),
            ),
    );
  }
}
