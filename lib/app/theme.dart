import 'package:material_ui/material_ui.dart';

import '../features/score/domain/faction.dart';

/// Farbpalette eines Themes. Dark und Light sind bewusst getrennt entworfen
/// (das helle Theme ist keine invertierte Variante des dunklen).
class AppPalette {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHighest,
    required this.outline,
    required this.muted,
    required this.text,
    required this.onPrimary,
    required this.resistance,
    required this.enlightened,
    required this.machina,
    required this.warning,
  });

  final Color background;
  final Color surface; // Karten
  final Color surfaceHigh; // Dialoge, Menüs
  final Color surfaceHighest; // Tooltips, Chips
  final Color outline;
  final Color muted;
  final Color text;
  final Color onPrimary;
  final Color resistance;
  final Color enlightened;
  final Color machina; // zurzeit ungenutzt (dient als Fehlerfarbe)
  final Color warning;

  static const dark = AppPalette(
    background: Color(0xFF101827),
    surface: Color(0xFF1B2C42),
    surfaceHigh: Color(0xFF22364F),
    surfaceHighest: Color(0xFF2A405B),
    outline: Color(0xFF2F4563),
    muted: Color(0xFF9DB0CB),
    text: Color(0xFFF4F7FF),
    onPrimary: Color(0xFF101827),
    resistance: Color(0xFF48A9FF),
    enlightened: Color(0xFF26B66D),
    machina: Color(0xFFEF4444),
    warning: Color(0xFFFFB74D),
  );

  static const light = AppPalette(
    background: Color(0xFFF1F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFFFFFFF),
    surfaceHighest: Color(0xFFE6EDF4),
    outline: Color(0xFFD3DCE7),
    muted: Color(0xFF56667C),
    text: Color(0xFF172438),
    onPrimary: Color(0xFFFFFFFF),
    resistance: Color(0xFF1676D2),
    enlightened: Color(0xFF16834C),
    machina: Color(0xFFD92D3F),
    warning: Color(0xFFB45309), // dunkleres Amber: auf Hell lesbar
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

abstract final class AppColors {
  // Dark-Werte, nur noch für Stellen ohne BuildContext (const). Wo ein
  // Context vorhanden ist, bitte faction()/warningOf() bzw. AppPalette.of.
  static const enlightened = Color(0xFF26B66D);
  static const resistance = Color(0xFF48A9FF);
  static const machina = Color(0xFFEF4444);
  static const warning = Color(0xFFFFB74D);
  static const accent = Color(0xFF48A9FF);

  static Color of(Faction faction) =>
      faction == Faction.enlightened ? enlightened : resistance;

  /// Fraktionsfarbe passend zum aktuellen Theme (hell/dunkel).
  static Color faction(BuildContext context, Faction faction) {
    final p = AppPalette.of(context);
    return faction == Faction.enlightened ? p.enlightened : p.resistance;
  }

  static Color warningOf(BuildContext context) =>
      AppPalette.of(context).warning;
}

ThemeData buildLightTheme() => _buildTheme(AppPalette.light, Brightness.light);

ThemeData buildDarkTheme() => _buildTheme(AppPalette.dark, Brightness.dark);

ThemeData _buildTheme(AppPalette p, Brightness brightness) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.resistance,
        brightness: brightness,
      ).copyWith(
        primary: p.resistance,
        onPrimary: p.onPrimary,
        secondary: p.enlightened,
        error: p.machina,
        surface: p.surface,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        outline: p.outline,
        outlineVariant: p.outline,
        surfaceContainerLowest: p.background,
        surfaceContainerLow: p.background,
        surfaceContainer: p.surface,
        surfaceContainerHigh: p.surfaceHigh,
        surfaceContainerHighest: p.surfaceHighest,
        surfaceTint: Colors.transparent,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.outline),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surfaceHigh,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surfaceHigh,
      surfaceTintColor: Colors.transparent,
    ),
    dividerColor: p.outline,
  );
}
