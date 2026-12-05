import 'package:flutter/material.dart';

/// Modes visuels du design system Simone : clair par défaut, sombre le soir,
/// et contraste élevé pour la basse vision.
enum SimoneThemeMode {
  clair('Thème clair', Icons.light_mode_outlined),
  sombre('Thème sombre', Icons.dark_mode_outlined),
  contraste('Contraste élevé', Icons.contrast);

  const SimoneThemeMode(this.label, this.icon);

  final String label;
  final IconData icon;
}

const simoneClair = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF24543E),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFDCE7D6),
  onPrimaryContainer: Color(0xFF24543E),
  secondary: Color(0xFF2F6B4F),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFF24543E),
  onSecondaryContainer: Color(0xFFFFFFFF),
  tertiary: Color(0xFFA84B26),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFFBEFD6),
  onTertiaryContainer: Color(0xFF7A4E00),
  error: Color(0xFF9A2F22),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9E3DE),
  onErrorContainer: Color(0xFF9A2F22),
  surface: Color(0xFFF6F1E7),
  onSurface: Color(0xFF1F2A2E),
  onSurfaceVariant: Color(0xFF4F5A55),
  surfaceContainerLowest: Color(0xFFFFFCF6),
  surfaceContainerLow: Color(0xFFFFFCF6),
  surfaceContainer: Color(0xFFF6F1E7),
  surfaceContainerHigh: Color(0xFFDCE7D6),
  surfaceContainerHighest: Color(0xFFDCE7D6),
  outline: Color(0xFF7C7466),
  outlineVariant: Color(0xFFD8CFBE),
  inverseSurface: Color(0xFF1F2A2E),
  onInverseSurface: Color(0xFFF6F1E7),
  inversePrimary: Color(0xFFA8C3A0),
  surfaceTint: Color(0xFF2F6B4F),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

const simoneSombre = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF9CCBB1),
  onPrimary: Color(0xFF13201B),
  primaryContainer: Color(0xFF2A3A33),
  onPrimaryContainer: Color(0xFFEDE6D8),
  secondary: Color(0xFF9CCBB1),
  onSecondary: Color(0xFF13201B),
  secondaryContainer: Color(0xFF9CCBB1),
  onSecondaryContainer: Color(0xFF13201B),
  tertiary: Color(0xFFE9A584),
  onTertiary: Color(0xFF1A2321),
  tertiaryContainer: Color(0xFF3A3120),
  onTertiaryContainer: Color(0xFFF2C977),
  error: Color(0xFFF4A79B),
  onError: Color(0xFF1A2321),
  errorContainer: Color(0xFF3A2421),
  onErrorContainer: Color(0xFFF4A79B),
  surface: Color(0xFF1A2321),
  onSurface: Color(0xFFEDE6D8),
  onSurfaceVariant: Color(0xFFA9B5AE),
  surfaceContainerLowest: Color(0xFF232E2B),
  surfaceContainerLow: Color(0xFF232E2B),
  surfaceContainer: Color(0xFF1A2321),
  surfaceContainerHigh: Color(0xFF2A3A33),
  surfaceContainerHighest: Color(0xFF2A3A33),
  outline: Color(0xFF6F7D77),
  outlineVariant: Color(0xFF3A4844),
  inverseSurface: Color(0xFFEDE6D8),
  onInverseSurface: Color(0xFF1A2321),
  inversePrimary: Color(0xFF5E7D5A),
  surfaceTint: Color(0xFF9CCBB1),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

const simoneContraste = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1B4A35),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFEEF4EA),
  onPrimaryContainer: Color(0xFF000000),
  secondary: Color(0xFF1B4A35),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFF1B4A35),
  onSecondaryContainer: Color(0xFFFFFFFF),
  tertiary: Color(0xFF8A3A1A),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFFFFFFF),
  onTertiaryContainer: Color(0xFF5C3A00),
  error: Color(0xFF7A1F15),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFFFFFF),
  onErrorContainer: Color(0xFF7A1F15),
  surface: Color(0xFFFFFDF7),
  onSurface: Color(0xFF000000),
  onSurfaceVariant: Color(0xFF2A3030),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFFFFFFF),
  surfaceContainer: Color(0xFFFFFDF7),
  surfaceContainerHigh: Color(0xFFEEF4EA),
  surfaceContainerHighest: Color(0xFFEEF4EA),
  outline: Color(0xFF000000),
  outlineVariant: Color(0xFF000000),
  inverseSurface: Color(0xFF000000),
  onInverseSurface: Color(0xFFFFFDF7),
  inversePrimary: Color(0xFFA8C3A0),
  surfaceTint: Color(0xFF1B4A35),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

ColorScheme colorSchemeForSimone(SimoneThemeMode mode) => switch (mode) {
      SimoneThemeMode.clair => simoneClair,
      SimoneThemeMode.sombre => simoneSombre,
      SimoneThemeMode.contraste => simoneContraste,
    };

/// Construit le thème Material 3 Simone adapté à l'Espace partenaire web.
ThemeData buildSimoneWebTheme(SimoneThemeMode mode) {
  final cs = colorSchemeForSimone(mode);
  const r12 = BorderRadius.all(Radius.circular(12));
  const r16 = Radius.circular(16);
  const minPartnerSize = Size(0, 48);

  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: minPartnerSize,
        shape: const RoundedRectangleBorder(borderRadius: r12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minPartnerSize,
        foregroundColor: cs.onSurface,
        side: BorderSide(color: cs.outline, width: 2),
        shape: const RoundedRectangleBorder(borderRadius: r12),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: r12,
        side: BorderSide(color: cs.onSurface, width: 3),
      ),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide(color: cs.onSurface, width: 1.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      selectedColor: cs.primaryContainer,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cs.surfaceContainerLowest,
      indicatorColor: cs.secondaryContainer,
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? cs.onSecondaryContainer
              : cs.onSurface,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: cs.surfaceContainerLowest,
      indicatorColor: cs.secondaryContainer,
      selectedIconTheme: IconThemeData(color: cs.onSecondaryContainer),
      unselectedIconTheme: IconThemeData(color: cs.onSurface),
      selectedLabelTextStyle: TextStyle(
        color: cs.onSurface,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(color: cs.onSurfaceVariant),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surfaceContainerLowest,
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: cs.outline, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: cs.onSurface, width: 3),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(r16),
        side: BorderSide(color: cs.onSurface, width: 3),
      ),
    ),
  );
}
