// The look of the app: the same presets as Sentinel and Sentinel Alert (Sentinel/sentinel/theme.py PRESETS).
// `AppTheme.use(preset, systemBrightness)` is called once per rebuild of the MaterialApp; the getters below
// (`card`, `text`, `accent` ...) then return the colours of the chosen preset, so screens do not carry their own
// dark / light pairs.
import 'package:flutter/material.dart';

class AppPalette {
  final bool light;
  final Color accent, bg, panel, card, input, border, text, muted;
  const AppPalette({
    required this.light,
    required this.accent,
    required this.bg,
    required this.panel,
    required this.card,
    required this.input,
    required this.border,
    required this.text,
    required this.muted,
  });
}

class AppTheme {
  AppTheme._();

  /// Order of the presets in the settings; `auto` follows the system.
  static const List<String> order = ['auto', 'dark', 'light', 'midnight', 'terminal', 'sepia', 'contrast'];

  static const AppPalette _dark = AppPalette(
      light: false,
      accent: Color(0xff0078d4),
      bg: Color(0xff0f0f0f),
      panel: Color(0xff161616),
      card: Color(0xff1a1a1a),
      input: Color(0xff252526),
      border: Color(0xff333333),
      text: Color(0xffffffff),
      muted: Color(0xff9a9a9a));

  static const AppPalette _light = AppPalette(
      light: true,
      accent: Color(0xff0078d4),
      bg: Color(0xfff3f2f1),
      panel: Color(0xffffffff),
      card: Color(0xffffffff),
      input: Color(0xffffffff),
      border: Color(0xffd2d0ce),
      text: Color(0xff201f1e),
      muted: Color(0xff605e5c));

  static const Map<String, AppPalette> presets = {
    'dark': _dark,
    'light': _light,
    'midnight': AppPalette(
        light: false,
        accent: Color(0xff3b82f6),
        bg: Color(0xff0b1220),
        panel: Color(0xff111a2e),
        card: Color(0xff16213a),
        input: Color(0xff16213a),
        border: Color(0xff22304d),
        text: Color(0xffe5edf9),
        muted: Color(0xff8b9ab5)),
    'terminal': AppPalette(
        light: false,
        accent: Color(0xff22c55e),
        bg: Color(0xff050a05),
        panel: Color(0xff0b130b),
        card: Color(0xff0f1d0f),
        input: Color(0xff0f1d0f),
        border: Color(0xff1f3a1f),
        text: Color(0xffd1fadf),
        muted: Color(0xff6b8f6b)),
    'sepia': AppPalette(
        light: true,
        accent: Color(0xffb5651d),
        bg: Color(0xfff4ecd8),
        panel: Color(0xfffbf5e6),
        card: Color(0xfffffaf0),
        input: Color(0xfffffaf0),
        border: Color(0xffe0d3b8),
        text: Color(0xff3b2f1e),
        muted: Color(0xff6b5c46)),
    'contrast': AppPalette(
        light: false,
        accent: Color(0xffffd400),
        bg: Color(0xff000000),
        panel: Color(0xff000000),
        card: Color(0xff0a0a0a),
        input: Color(0xff111111),
        border: Color(0xffffffff),
        text: Color(0xffffffff),
        muted: Color(0xffd0d0d0)),
  };

  static AppPalette _current = _dark;
  static String _preset = 'dark';

  /// A known preset name, else `auto`.
  static String normalize(String? preset) => order.contains(preset) ? preset! : 'auto';

  /// Chooses the palette; `auto` becomes dark or light by the system setting.
  static void use(String? preset, Brightness system) {
    _preset = normalize(preset);
    _current = _preset == 'auto' ? (system == Brightness.light ? _light : _dark) : presets[_preset]!;
  }

  static String get preset => _preset;
  static AppPalette get p => _current;
  static bool get isLight => _current.light;

  static Color get accent => _current.accent;
  static Color get bg => _current.bg;
  static Color get panel => _current.panel;
  static Color get card => _current.card;
  static Color get input => _current.input;
  static Color get border => _current.border;
  static Color get text => _current.text;
  static Color get muted => _current.muted;
  /// Body text a little softer than `text`.
  static Color get text2 => _current.text.withValues(alpha: 0.85);
  /// Text a step quieter than `muted` (hints, timestamps).
  static Color get faint => _current.muted.withValues(alpha: 0.7);
  /// A thin separator or an outline.
  static Color get line => _current.border.withValues(alpha: _current.light ? 0.7 : 0.9);

  static ThemeData data() {
    final p = _current;
    final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: p.light ? Brightness.light : Brightness.dark)
        .copyWith(primary: p.accent, surface: p.card, onSurface: p.text);
    return ThemeData(
      brightness: p.light ? Brightness.light : Brightness.dark,
      colorScheme: scheme,
      primaryColor: p.accent,
      scaffoldBackgroundColor: p.bg,
      cardColor: p.card,
      dividerColor: p.border,
      canvasColor: p.panel,
      appBarTheme: AppBarTheme(backgroundColor: p.panel, foregroundColor: p.text, elevation: 0),
      textTheme: ThemeData(brightness: p.light ? Brightness.light : Brightness.dark).textTheme.apply(bodyColor: p.text, displayColor: p.text),
    );
  }
}
