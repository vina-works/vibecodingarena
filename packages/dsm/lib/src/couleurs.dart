import 'package:flutter/material.dart';

/// Modes visuels de Simone : clair par défaut, sombre le soir, et contraste
/// élevé pour la basse vision. Les couleurs viennent des jetons du design
/// system (docs/marque/ecrans/styles/tokens.css).
enum SimoneThemeMode {
  clair('Thème clair', Icons.light_mode_outlined),
  sombre('Thème sombre', Icons.dark_mode_outlined),
  contraste('Contraste élevé', Icons.contrast);

  const SimoneThemeMode(this.label, this.icon);

  final String label;
  final IconData icon;

  ColorScheme get colorScheme => switch (this) {
    SimoneThemeMode.clair => simoneClair,
    SimoneThemeMode.sombre => simoneSombre,
    SimoneThemeMode.contraste => simoneContraste,
  };
}

const ColorScheme simoneClair = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF24543E), // foret-profond
  onPrimary: Color(0xFFFFFFFF), // sur-foret
  primaryContainer: Color(0xFFDCE7D6), // sauge-fond
  onPrimaryContainer: Color(0xFF24543E), // foret-profond
  secondary: Color(0xFF2F6B4F), // foret
  onSecondary: Color(0xFFFFFFFF), // sur-foret
  secondaryContainer: Color(0xFF24543E), // foret-profond
  onSecondaryContainer: Color(0xFFFFFFFF), // sur-foret
  tertiary: Color(0xFFA84B26), // action
  onTertiary: Color(0xFFFFFFFF), // sur-action
  tertiaryContainer: Color(0xFFFBEFD6), // statut-attente-fond
  onTertiaryContainer: Color(0xFF7A4E00), // statut-attente
  error: Color(0xFF9A2F22), // statut-personne
  onError: Color(0xFFFFFFFF), // sur-action
  errorContainer: Color(0xFFF9E3DE), // statut-personne-fond
  onErrorContainer: Color(0xFF9A2F22), // statut-personne
  surface: Color(0xFFF6F1E7), // papier
  onSurface: Color(0xFF1F2A2E), // encre
  onSurfaceVariant: Color(0xFF4F5A55), // encre-douce
  surfaceContainerLowest: Color(0xFFFFFCF6), // carte
  surfaceContainerLow: Color(0xFFFFFCF6), // carte
  surfaceContainer: Color(0xFFF6F1E7), // papier
  surfaceContainerHigh: Color(0xFFDCE7D6), // sauge-fond
  surfaceContainerHighest: Color(0xFFDCE7D6), // sauge-fond
  outline: Color(0xFF7C7466), // trait-fort
  outlineVariant: Color(0xFFD8CFBE), // trait
  inverseSurface: Color(0xFF1F2A2E), // encre
  onInverseSurface: Color(0xFFF6F1E7), // papier
  inversePrimary: Color(0xFFA8C3A0), // sauge
  surfaceTint: Color(0xFF2F6B4F), // foret
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

const ColorScheme simoneSombre = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF9CCBB1), // foret-profond
  onPrimary: Color(0xFF13201B), // sur-foret
  primaryContainer: Color(0xFF2A3A33), // sauge-fond
  onPrimaryContainer: Color(0xFF9CCBB1), // foret-profond
  secondary: Color(0xFF9CCBB1), // foret
  onSecondary: Color(0xFF13201B), // sur-foret
  secondaryContainer: Color(0xFF9CCBB1), // foret-profond
  onSecondaryContainer: Color(0xFF13201B), // sur-foret
  tertiary: Color(0xFFE9A584), // action
  onTertiary: Color(0xFF1A2321), // sur-action
  tertiaryContainer: Color(0xFF3A3120), // statut-attente-fond
  onTertiaryContainer: Color(0xFFF2C977), // statut-attente
  error: Color(0xFFF4A79B), // statut-personne
  onError: Color(0xFF1A2321), // sur-action
  errorContainer: Color(0xFF3A2421), // statut-personne-fond
  onErrorContainer: Color(0xFFF4A79B), // statut-personne
  surface: Color(0xFF1A2321), // papier
  onSurface: Color(0xFFEDE6D8), // encre
  onSurfaceVariant: Color(0xFFA9B5AE), // encre-douce
  surfaceContainerLowest: Color(0xFF232E2B), // carte
  surfaceContainerLow: Color(0xFF232E2B), // carte
  surfaceContainer: Color(0xFF1A2321), // papier
  surfaceContainerHigh: Color(0xFF2A3A33), // sauge-fond
  surfaceContainerHighest: Color(0xFF2A3A33), // sauge-fond
  outline: Color(0xFF6F7D77), // trait-fort
  outlineVariant: Color(0xFF3A4844), // trait
  inverseSurface: Color(0xFFEDE6D8), // encre
  onInverseSurface: Color(0xFF1A2321), // papier
  inversePrimary: Color(0xFF5E7D5A), // sauge
  surfaceTint: Color(0xFF9CCBB1), // foret
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

const ColorScheme simoneContraste = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1B4A35), // foret-profond
  onPrimary: Color(0xFFFFFFFF), // sur-foret
  primaryContainer: Color(0xFFEEF4EA), // sauge-fond
  onPrimaryContainer: Color(0xFF1B4A35), // foret-profond
  secondary: Color(0xFF1B4A35), // foret
  onSecondary: Color(0xFFFFFFFF), // sur-foret
  secondaryContainer: Color(0xFF1B4A35), // foret-profond
  onSecondaryContainer: Color(0xFFFFFFFF), // sur-foret
  tertiary: Color(0xFF8A3A1A), // action
  onTertiary: Color(0xFFFFFFFF), // sur-action
  tertiaryContainer: Color(0xFFFFFFFF), // statut-attente-fond
  onTertiaryContainer: Color(0xFF5C3A00), // statut-attente
  error: Color(0xFF7A1F15), // statut-personne
  onError: Color(0xFFFFFFFF), // sur-action
  errorContainer: Color(0xFFFFFFFF), // statut-personne-fond
  onErrorContainer: Color(0xFF7A1F15), // statut-personne
  surface: Color(0xFFFFFDF7), // papier
  onSurface: Color(0xFF000000), // encre
  onSurfaceVariant: Color(0xFF2A3030), // encre-douce
  surfaceContainerLowest: Color(0xFFFFFFFF), // carte
  surfaceContainerLow: Color(0xFFFFFFFF), // carte
  surfaceContainer: Color(0xFFFFFDF7), // papier
  surfaceContainerHigh: Color(0xFFEEF4EA), // sauge-fond
  surfaceContainerHighest: Color(0xFFEEF4EA), // sauge-fond
  outline: Color(0xFF000000), // trait-fort
  outlineVariant: Color(0xFF000000), // trait
  inverseSurface: Color(0xFF000000), // encre
  onInverseSurface: Color(0xFFFFFDF7), // papier
  inversePrimary: Color(0xFFA8C3A0), // sauge
  surfaceTint: Color(0xFF1B4A35), // foret
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);
