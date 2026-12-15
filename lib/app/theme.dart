import 'package:material_ui/material_ui.dart';

import '../features/score/domain/faction.dart';

abstract final class AppColors {
  static const enlightened = Color(0xFF3DDC84);
  static const resistance = Color(0xFF3FA9F5);
  static const warning = Color(0xFFFFB74D);
  static const accent = Color(0xFF5FE3D2);

  static Color of(Faction faction) =>
      faction == Faction.enlightened ? enlightened : resistance;
}

ThemeData buildLightTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF00838F),
        brightness: Brightness.light,
      ).copyWith(
        surface: Colors.white,
        onSurfaceVariant: const Color(0xFF57606A),
        outline: const Color(0xFFD0D7DE),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF4F6F9),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFFF4F6F9),
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFD0D7DE)),
      ),
    ),
  );
}

ThemeData buildDarkTheme() {
  const backgroundDark = Color(0xFF070B12);
  const surfaceDark = Color(0xFF101826);
  const outlineDark = Color(0xFF223249);
  const mutedDark = Color(0xFF8A9BB3);

  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.accent,
        brightness: Brightness.dark,
      ).copyWith(
        surface: surfaceDark,
        onSurfaceVariant: mutedDark,
        outline: outlineDark,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: backgroundDark,
    appBarTheme: const AppBarTheme(
      backgroundColor: backgroundDark,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: surfaceDark,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: outlineDark),
      ),
    ),
  );
}
