// The look of the app: every colour is here and nowhere else. They are the colours of the web (sentinel/static/style.css,
// `:root` and the light theme). Where a colour of the web is not readable as text (contrast below 4.5:1), a darker or a
// lighter step of the same hue stands in for it; the colour of the web is in the note next to it.
// `AppTheme.use(look, systemBrightness)` is called once per rebuild of the MaterialApp; the getters then return the
// colours of the chosen look, so screens do not carry their own dark / light pairs.
import 'package:flutter/material.dart';

class AppPalette {
  final bool light;
  final Color bg, card, input, border, text, muted, accent, onFill, red, orange, yellow, low, green, blue, purple;
  const AppPalette({
    required this.light,
    required this.bg,
    required this.card,
    required this.input,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onFill,
    required this.red,
    required this.orange,
    required this.yellow,
    required this.low,
    required this.green,
    required this.blue,
    required this.purple,
  });

  /// The same look with another accent.
  AppPalette accented(Color c) => AppPalette(
      light: light, bg: bg, card: card, input: input, border: border, text: text, muted: muted, accent: c,
      onFill: onFill, red: red, orange: orange, yellow: yellow, low: low, green: green, blue: blue, purple: purple);

  /// The background of a label in [c]: a thin layer of the same colour on a card.
  Color soft(Color c) => Color.alphaBlend(c.withValues(alpha: light ? 0.1 : 0.16), card);

  /// The background of a whole row in [c]: weaker than a label, so that a long list stays calm.
  Color tint(Color c) => Color.alphaBlend(c.withValues(alpha: light ? 0.06 : 0.09), bg);
}

class AppTheme {
  AppTheme._();

  /// Order in the settings; `auto` follows the phone.
  static const List<String> order = ['light', 'dark', 'auto'];

  /// Around the globe of Alert, dark in both looks: the background of its page.
  static const Color sky = Color(0xff02060a);

  static const AppPalette light = AppPalette(
      light: true,
      bg: Color(0xfff3f2f1),
      card: Color(0xffffffff),
      input: Color(0xffffffff),
      border: Color(0xffe1dfdd),
      text: Color(0xff201f1e),
      muted: Color(0xff605e5c),
      accent: Color(0xff006cbe), // web #0078d4
      onFill: Color(0xffffffff),
      red: Color(0xffc21f1f), // web #ef4444, critical
      orange: Color(0xffa84300), // web #f97316, high
      yellow: Color(0xff8a5a00), // web #f59e0b, medium
      low: Color(0xff5c656f), // web #8b949e, low
      green: Color(0xff107c10),
      blue: Color(0xff0f6c7b), // web #17a2b8
      purple: Color(0xff8424e0)); // web #a855f7

  static const AppPalette dark = AppPalette(
      light: false,
      bg: Color(0xff0f0f0f),
      card: Color(0xff1a1a1a),
      input: Color(0xff252526),
      border: Color(0xff333333),
      text: Color(0xffffffff),
      muted: Color(0xffa6a6a6), // web #9a9a9a
      accent: Color(0xff4aa8f0), // web #0078d4
      onFill: Color(0xff06213b),
      red: Color(0xffff7b7b), // web #ef4444, critical
      orange: Color(0xfffb9a55), // web #f97316, high
      yellow: Color(0xfff5b545), // web #f59e0b, medium
      low: Color(0xffa3abb5), // web #8b949e, low
      green: Color(0xff6ccb6c), // web #107c10
      blue: Color(0xff4cc3d6), // web #17a2b8
      purple: Color(0xffc79bfa)); // web #a855f7

  /// The soft circle behind a drawing. Its outlines are dark, so it is light in both looks.
  static const Color drawingCircle = Color(0xffddf4f9);

  static AppPalette _current = light;

  /// A known look, else `auto`: also for the looks of older versions that are gone.
  static String normalize(String? look) => order.contains(look) ? look! : 'auto';

  /// [wallpaper]: the accents Android derives from the wallpaper, a dark one for the light look and a light one for
  /// the dark one. Only the accent follows it: the other colours say something.
  static void use(String? look, Brightness system, [(Color, Color)? wallpaper]) {
    final base = switch (normalize(look)) {
      'light' => light,
      'dark' => dark,
      _ => system == Brightness.light ? light : dark,
    };
    _current = wallpaper == null ? base : base.accented(base.light ? wallpaper.$1 : wallpaper.$2);
  }

  static AppPalette get p => _current;
  static bool get isLight => _current.light;

  static Color get accent => _current.accent;
  static Color get bg => _current.bg;
  static Color get card => _current.card;
  static Color get input => _current.input;
  static Color get text => _current.text;
  static Color get muted => _current.muted;

  /// Text and icons on a filled button of any colour.
  static Color get onFill => _current.onFill;

  /// Body text a little softer than `text`.
  static Color get text2 => _current.text.withValues(alpha: 0.85);

  /// A separator or an outline.
  static Color get line => _current.border;
  static Color get red => _current.red;
  static Color get orange => _current.orange;
  static Color get yellow => _current.yellow;
  static Color get low => _current.low;
  static Color get green => _current.green;
  static Color get blue => _current.blue;
  static Color get purple => _current.purple;
  static Color soft(Color c) => _current.soft(c);
  static Color tint(Color c) => _current.tint(c);

  static const _button = Size(64, 44);
  static final _corner = RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));
  // A style of a button or of a title replaces the one of the theme, so it has to name the family itself.
  static const _font = 'Roboto';
  static const _label = TextStyle(fontFamily: _font, fontSize: 14, fontWeight: FontWeight.w600);

  static ThemeData data() {
    final p = _current;
    final brightness = p.light ? Brightness.light : Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(
        primary: p.accent,
        onPrimary: p.onFill,
        secondaryContainer: p.soft(p.accent),
        onSecondaryContainer: p.accent,
        error: p.red,
        onError: p.onFill,
        surface: p.card,
        surfaceContainer: p.card,
        surfaceContainerHigh: p.card,
        surfaceContainerHighest: p.input,
        surfaceContainerLow: p.card,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        outline: p.border,
        outlineVariant: p.border);
    OutlineInputBorder edge(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      primaryColor: p.accent,
      scaffoldBackgroundColor: p.bg,
      cardColor: p.card,
      dividerColor: p.border,
      canvasColor: p.card,
      appBarTheme: AppBarTheme(backgroundColor: p.bg, foregroundColor: p.text, elevation: 0, scrolledUnderElevation: 0,
          // The same for every page, so that the heading does not jump between them.
          titleSpacing: 0, toolbarHeight: 60,
          titleTextStyle: TextStyle(fontFamily: _font, color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
      cardTheme: const CardThemeData(elevation: 0),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 20), horizontalTitleGap: 14, minLeadingWidth: 22, minTileHeight: 48, minVerticalPadding: 7),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()}),
      textTheme: ThemeData(brightness: brightness).textTheme.apply(bodyColor: p.text, displayColor: p.text),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
          backgroundColor: p.accent, foregroundColor: p.onFill, minimumSize: _button, shape: _corner, textStyle: _label)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
          backgroundColor: p.accent, foregroundColor: p.onFill, elevation: 0, minimumSize: _button, shape: _corner, textStyle: _label)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
          foregroundColor: p.text, side: BorderSide(color: p.border), minimumSize: _button, shape: _corner, textStyle: _label)),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.accent, textStyle: _label)),
      chipTheme: ChipThemeData(
          backgroundColor: p.bg,
          selectedColor: p.soft(p.accent),
          checkmarkColor: p.accent,
          side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: s.contains(WidgetState.selected) ? p.soft(p.accent) : p.border)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          labelStyle: TextStyle(fontFamily: _font, fontSize: 13, fontWeight: FontWeight.w500, color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.text))),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: p.text, contentTextStyle: TextStyle(fontFamily: _font, color: p.onFill, fontSize: 14), actionTextColor: p.onFill, behavior: SnackBarBehavior.floating),
      inputDecorationTheme: InputDecorationTheme(
          filled: true, fillColor: p.input, hintStyle: TextStyle(color: p.muted), labelStyle: TextStyle(color: p.muted),
          border: edge(p.border), enabledBorder: edge(p.border), focusedBorder: edge(p.accent, 1.5)),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: p.card,
          indicatorColor: p.soft(p.accent),
          height: 64,
          elevation: 0,
          iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? p.accent : p.muted)),
          labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontFamily: _font, 
              fontSize: 12, color: s.contains(WidgetState.selected) ? p.accent : p.muted, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400))),
    );
  }
}
