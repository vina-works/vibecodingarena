import 'package:flutter/material.dart';

import 'couleurs.dart';
import 'extension.dart';
import 'taille.dart';

/// Thème Material 3 de Simone, pour un [mode] de couleur et une [taille].
///
/// Le design system thématise les widgets Material, il ne les redessine pas :
/// pas d'ombre, des bordures encre de 3 px, rayons 12 (moyen) et 16 (grand).
ThemeData buildSimoneTheme({
  SimoneThemeMode mode = SimoneThemeMode.clair,
  SimoneTaille taille = SimoneTaille.famille,
}) {
  final cs = mode.colorScheme;
  final couleurs = switch (mode) {
    SimoneThemeMode.clair => SimoneCouleurs.clair,
    SimoneThemeMode.sombre => SimoneCouleurs.sombre,
    SimoneThemeMode.contraste => SimoneCouleurs.contraste,
  };
  const r8 = BorderRadius.all(Radius.circular(8));
  const r12 = BorderRadius.all(Radius.circular(12));
  const r16 = BorderRadius.all(Radius.circular(16));
  final cible = Size(0, taille.cible);
  final libelle = TextStyle(
    fontSize: taille.libelle,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: cs);
  final texte = base.textTheme
      .copyWith(
        headlineMedium: TextStyle(
          fontSize: taille.titre,
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          fontSize: taille.corps + 4,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        bodyLarge: TextStyle(fontSize: taille.corps, height: 1.4),
        bodyMedium: TextStyle(fontSize: taille.corps, height: 1.4),
        labelLarge: libelle,
      )
      .apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);

  return base.copyWith(
    scaffoldBackgroundColor: cs.surface,
    textTheme: texte,
    extensions: [couleurs],
    iconTheme: IconThemeData(color: cs.onSurface, size: taille.icone),
    appBarTheme: AppBarTheme(
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: cible,
        textStyle: libelle,
        shape: const RoundedRectangleBorder(borderRadius: r12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: cible,
        textStyle: libelle,
        foregroundColor: cs.onSurface,
        side: BorderSide(color: cs.outline, width: 2),
        shape: const RoundedRectangleBorder(borderRadius: r12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: cible, textStyle: libelle),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: Size(taille.cible, taille.cible),
        iconSize: taille.icone,
      ),
    ),
    listTileTheme: ListTileThemeData(minTileHeight: taille.cible),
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
      shape: const RoundedRectangleBorder(borderRadius: r8),
      selectedColor: cs.primaryContainer,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: taille.barre,
      backgroundColor: cs.surfaceContainerLowest,
      indicatorColor: cs.secondaryContainer,
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(
        libelle.copyWith(color: cs.onSurface),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: taille.icone,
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
        borderRadius: r8,
        borderSide: BorderSide(color: cs.outline, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.onSurface, width: 3),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: r16,
        side: BorderSide(color: cs.onSurface, width: 3),
      ),
    ),
  );
}
