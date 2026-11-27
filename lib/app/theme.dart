import 'package:material_ui/material_ui.dart';

import '../features/score/domain/faction.dart';

abstract final class AppColors {
  static const background = Color(0xFF070B12);
  static const surface = Color(0xFF101826);
  static const outline = Color(0xFF223249);
  static const accent = Color(0xFF5FE3D2);
  static const enlightened = Color(0xFF3DDC84);
  static const resistance = Color(0xFF3FA9F5);
  static const muted = Color(0xFF8A9BB3);
  static const warning = Color(0xFFFFB74D);

  static Color of(Faction faction) =>
      faction == Faction.enlightened ? enlightened : resistance;
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.accent,
    brightness: Brightness.dark,
  ).copyWith(surface: AppColors.surface);

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.outline),
      ),
    ),
  );
}
