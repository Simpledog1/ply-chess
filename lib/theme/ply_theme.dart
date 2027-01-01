import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/review.dart';

/// Windows at least this wide get the three-column desktop layout.
const desktopWidth = 1000.0;

/// The accent for main buttons, switches and the chosen tab: Catppuccin Mauve,
/// from Mocha in dark mode and Latte in light mode.
const accentDark = Color(0xFFCBA6F7);
const accentLight = Color(0xFF8839EF);

/// Spacing scale.
abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0;
}

/// Corner radii: controls and chips, then panels and dialogs.
const controlRadius = 4.0;
const panelRadius = 6.0;

/// Corners of the small boards inside cards.
const miniBoardRadius = 10.0;

/// The corner radii of a screen. Most use [standard]; the card screens
/// (Today, Puzzle Training's set-up and builder, Insights) are [soft].
class PlyCorners extends ThemeExtension<PlyCorners> {
  const PlyCorners({
    required this.panel,
    required this.tile,
    required this.control,
    required this.pill,
  });

  static const standard = PlyCorners(
    panel: panelRadius,
    tile: controlRadius,
    control: controlRadius,
    pill: controlRadius,
  );
  static const soft = PlyCorners(panel: 16, tile: 12, control: 10, pill: 99);

  /// Cards; then tiles, chosen rows and banners inside them; then buttons and
  /// fields; then small badges, round at both ends.
  final double panel, tile, control, pill;

  static PlyCorners of(BuildContext context) =>
      Theme.of(context).extension<PlyCorners>() ?? standard;

  @override
  PlyCorners copyWith() => this;

  @override
  PlyCorners lerp(PlyCorners? other, double t) => t < 0.5 ? this : other!;
}

/// Gives the screen below it the [PlyCorners.soft] corners, Material's own
/// buttons, fields, chips and menus included.
class SoftCorners extends StatelessWidget {
  const SoftCorners({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const corners = PlyCorners.soft;
    final t = Theme.of(context);
    final radius = BorderRadius.circular(corners.control);
    final shape = WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(borderRadius: radius),
    );
    final fields = t.inputDecorationTheme;
    InputBorder? round(InputBorder? b) =>
        b is OutlineInputBorder ? b.copyWith(borderRadius: radius) : b;
    return Theme(
      data: t.copyWith(
        extensions: [...t.extensions.values, corners],
        filledButtonTheme: FilledButtonThemeData(
          style: t.filledButtonTheme.style?.copyWith(shape: shape),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: t.outlinedButtonTheme.style?.copyWith(shape: shape),
        ),
        textButtonTheme: TextButtonThemeData(
          style: t.textButtonTheme.style?.copyWith(shape: shape),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: t.iconButtonTheme.style?.copyWith(shape: shape),
        ),
        segmentedButtonTheme: SegmentedButtonThemeData(
          style: t.segmentedButtonTheme.style?.copyWith(shape: shape),
        ),
        inputDecorationTheme: fields.copyWith(
          border: round(fields.border),
          enabledBorder: round(fields.enabledBorder),
          focusedBorder: round(fields.focusedBorder),
        ),
        chipTheme: t.chipTheme.copyWith(shape: const StadiumBorder()),
      ),
      child: child,
    );
  }
}

/// Digits of equal width, so evaluations and counts never shift.
const tabularFigures = [FontFeature.tabularFigures()];

/// The app's colours: Catppuccin Mocha in dark mode, Latte in light mode.
/// Flat surfaces, two text colours, one hairline and the semantic colours.
class PlyPalette extends ThemeExtension<PlyPalette> {
  const PlyPalette({
    required this.sidebar,
    required this.background,
    required this.panel,
    required this.card,
    required this.menu,
    required this.raised,
    required this.line,
    required this.edge,
    required this.text,
    required this.muted,
    required this.disabled,
    required this.green,
    required this.yellow,
    required this.peach,
    required this.red,
    required this.blue,
  });

  final Color sidebar; // navigation rail and bar
  final Color background; // canvas
  final Color panel; // cards, side panel, dialogs
  final Color card; // a block inside a panel
  final Color menu; // menus and tooltips
  final Color raised; // hover, selection, buttons, tracks
  final Color line; // hairline dividers

  /// A control's outline: stronger than [line] on light surfaces, so inputs
  /// and segments keep a crisp edge.
  final Color edge;
  final Color text;
  final Color muted;
  final Color disabled;

  /// Good, inaccurate, mistaken and lost; [blue] is for neutral charts. These
  /// are fills: for text use [classInk].
  final Color green, yellow, peach, red, blue;

  static const dark = PlyPalette(
    sidebar: Color(0xFF11111B), // Crust
    background: Color(0xFF181825), // Mantle
    panel: Color(0xFF1E1E2E), // Base
    card: Color(0xFF313244), // Surface0
    menu: Color(0xFF313244), // Surface0
    raised: Color(0xFF313244), // Surface0
    line: Color(0xFF45475A), // Surface1
    edge: Color(0xFF45475A), // Surface1
    text: Color(0xFFCDD6F4), // Text
    muted: Color(0xFFA6ADC8), // Subtext0
    disabled: Color(0xFF6C7086), // Overlay0
    green: Color(0xFFA6E3A1),
    yellow: Color(0xFFF9E2AF),
    peach: Color(0xFFFAB387),
    red: Color(0xFFF38BA8),
    blue: Color(0xFF89B4FA),
  );

  static const light = PlyPalette(
    sidebar: Color(0xFFE6E9EF), // Mantle
    background: Color(0xFFEFF1F5), // Base
    panel: Color(0xFFFFFFFF),
    card: Color(0xFFE6E9EF), // Mantle
    menu: Color(0xFFFFFFFF),
    raised: Color(0xFFCCD0DA), // Surface0
    line: Color(0xFFBCC0CC), // Surface1
    edge: Color(0xFF8C8FA1), // Overlay1
    text: Color(0xFF4C4F69), // Text
    // Subtext1: Subtext0 (#6C6F85) is only 4.4:1 on the canvas.
    muted: Color(0xFF5C5F77),
    disabled: Color(0xFF9CA0B0), // Overlay0
    green: Color(0xFF40A02B),
    yellow: Color(0xFFDF8E1D),
    peach: Color(0xFFFE640B),
    red: Color(0xFFD20F39),
    blue: Color(0xFF1E66F5),
  );

  /// Secondary text on [surface]: [muted] where that reads at 4.5:1, else
  /// [text] (Latte's Surface0 is too dark for a softer grey).
  Color mutedOn(Color surface) =>
      contrastRatio(muted, surface) >= 4.5 ? muted : text;

  /// A side panel or page section: flat, with a hairline edge.
  BoxDecoration panelBox({Color? accent, double radius = panelRadius}) =>
      _box(panel, accent, radius);

  /// A block raised inside a panel.
  BoxDecoration cardBox({Color? accent}) => _box(card, accent, panelRadius);

  /// [accent] marks the box with a thin left bar.
  BoxDecoration _box(Color color, Color? accent, double radius) =>
      BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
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
      sidebar: mix(sidebar, other.sidebar),
      background: mix(background, other.background),
      panel: mix(panel, other.panel),
      card: mix(card, other.card),
      menu: mix(menu, other.menu),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      edge: mix(edge, other.edge),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      disabled: mix(disabled, other.disabled),
      green: mix(green, other.green),
      yellow: mix(yellow, other.yellow),
      peach: mix(peach, other.peach),
      red: mix(red, other.red),
      blue: mix(blue, other.blue),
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
  const BoardTheme(
    this.light,
    this.dark, {
    this.lastMove = BoardColors.lastMove,
    this.selected = BoardColors.selected,
    this.check = BoardColors.check,
  });
  final Color light;
  final Color dark;
  final Color lastMove;
  final Color selected;
  final Color check;

  @override
  BoardTheme copyWith({Color? light, Color? dark}) => BoardTheme(
    light ?? this.light,
    dark ?? this.dark,
    lastMove: lastMove,
    selected: selected,
    check: check,
  );

  @override
  BoardTheme lerp(BoardTheme? other, double t) => other == null
      ? this
      : BoardTheme(
          Color.lerp(light, other.light, t)!,
          Color.lerp(dark, other.dark, t)!,
          lastMove: Color.lerp(lastMove, other.lastMove, t)!,
          selected: Color.lerp(selected, other.selected, t)!,
          check: Color.lerp(check, other.check, t)!,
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
  final onAccent = b == Brightness.dark ? p.sidebar : Colors.white;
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
        error: p.red,
        onError: onAccent,
        inverseSurface: p.text,
        onInverseSurface: p.background,
        inversePrimary: b == Brightness.dark ? accentLight : accentDark,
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
    disabledColor: p.disabled,
    visualDensity: VisualDensity.compact,
    textTheme: _textTheme(
      ThemeData(brightness: b, useMaterial3: true).textTheme,
    ).apply(bodyColor: p.text, displayColor: p.text),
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
        color: p.menu,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: p.line),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(color: p.menu, shape: surface),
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
      backgroundColor: p.sidebar,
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
      fillColor: p.card,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        borderSide: b == Brightness.dark
            ? BorderSide.none
            : BorderSide(color: p.edge),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        borderSide: BorderSide(color: p.edge),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        borderSide: BorderSide(color: accent, width: 1.5),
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
            inactiveTrackColor: p.raised,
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

/// Classification colours, used for badges, charts and symbols.
Color classColor(BuildContext context, MoveClass c) {
  final p = PlyPalette.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  // Catppuccin's Teal, Sapphire and Rosewater set apart the ratings that are
  // neither good nor bad; the in-between ones are mixed from the palette.
  return switch (c) {
    MoveClass.brilliant =>
      dark ? const Color(0xFF94E2D5) : const Color(0xFF179299),
    MoveClass.critical =>
      dark ? const Color(0xFF74C7EC) : const Color(0xFF209FB5),
    MoveClass.best => p.green,
    MoveClass.excellent => Color.lerp(p.green, p.yellow, 0.4)!,
    MoveClass.good => Color.lerp(p.green, p.muted, 0.6)!,
    MoveClass.theory =>
      dark ? const Color(0xFFF5E0DC) : const Color(0xFFDC8A78),
    MoveClass.inaccuracy => p.yellow,
    MoveClass.mistake => p.peach,
    MoveClass.blunder => p.red,
    // Overlay2.
    MoveClass.forced =>
      dark ? const Color(0xFF9399B2) : const Color(0xFF7C7F93),
  };
}

/// Whether the text is too large for the window to keep things side by side:
/// a phone at about twice the text size. Rows are stacked then.
bool crowded(BuildContext context) =>
    MediaQuery.sizeOf(context).width <
    MediaQuery.textScalerOf(context).scale(240);

/// Whether [width] has room for two columns of cards side by side: a desktop
/// window, unless the text is so large that both would be cramped.
bool twoColumns(BuildContext context, double width) =>
    width >=
    math.max(860, MediaQuery.textScalerOf(context).scale(14) / 14 * 620);

/// The fill, text and edge of something tinted with [color] on a panel; the
/// text has at least 4.5:1 on that fill.
({Color fill, Color ink, Color edge}) tintOf(
  BuildContext context,
  Color color, {
  double strength = 0.16,
}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final fill = Color.alphaBlend(
    color.withValues(alpha: strength),
    PlyPalette.of(context).panel,
  );
  return (
    fill: fill,
    ink: inkFor(color, fill, towards: dark ? Colors.white : Colors.black),
    edge: color,
  );
}

/// The Mauve accent as a tint: the chosen segment and secondary main buttons.
({Color fill, Color ink, Color edge}) accentTint(BuildContext context) =>
    tintOf(context, Theme.of(context).colorScheme.primary);

/// An outlined button low enough for a list row.
ButtonStyle compactButton(BuildContext context) => OutlinedButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  minimumSize: const Size(0, 30),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// An outlined button in the accent's tint, between filled and outlined.
ButtonStyle tintedButton(BuildContext context) {
  final t = accentTint(context);
  return OutlinedButton.styleFrom(
    backgroundColor: t.fill,
    foregroundColor: t.ink,
    side: BorderSide(color: t.edge),
  );
}

/// A text button that reads as a link.
ButtonStyle linkButton(BuildContext context) => TextButton.styleFrom(
  foregroundColor: Theme.of(context).colorScheme.primary,
);

/// WCAG contrast ratio of two colours.
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// [color] mixed [towards] black (or white) until it has at least 4.5:1
/// contrast on [surface].
Color inkFor(Color color, Color surface, {Color towards = Colors.black}) {
  var out = color;
  for (var t = 0.0; t <= 1 && contrastRatio(out, surface) < 4.5; t += 0.05) {
    out = Color.lerp(color, towards, t)!;
  }
  return out;
}

/// [classColor] for text: at least 4.5:1 on every surface, darkened for that
/// in light mode and, for the greys, lightened a little in dark mode.
Color classInk(BuildContext context, MoveClass c) =>
    inkOf(context, classColor(context, c));

/// Any palette colour as text, as [classInk] does.
Color inkOf(BuildContext context, Color color) {
  final p = PlyPalette.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return inkFor(color, p.raised, towards: dark ? Colors.white : Colors.black);
}

/// Catppuccin's Crust: symbols on light fills.
const darkInk = Color(0xFF11111B);

/// A badge's fill and the colour of the symbol on it, at least 4.5:1: a dark
/// symbol when the colour is light enough for it, else a white one, on a fill
/// darkened as far as that needs.
(Color, Color) badgeColors(Color fill) => contrastRatio(darkInk, fill) >= 4.5
    ? (fill, darkInk)
    : (inkFor(fill, Colors.white), Colors.white);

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
    final (fill, glyph) = badgeColors(classColor(context, cls));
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
