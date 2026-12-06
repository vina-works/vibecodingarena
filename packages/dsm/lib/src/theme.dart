import 'package:flutter/material.dart';

import 'couleurs.dart';
import 'extension.dart';
import 'taille.dart';

/// Polices déclarées dans le pubspec de vca_dsm, d'où le préfixe `packages/`.
const _texte = 'packages/vca_dsm/Atkinson Hyperlegible Next';
const _titre = 'packages/vca_dsm/Garet';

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
    fontFamily: _texte,
    fontSize: taille.libelle,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: cs, fontFamily: _texte);
  // Titres en Garet Heavy, tout le reste en Atkinson Hyperlegible Next.
  TextStyle titre(double taillePx) => TextStyle(
    fontFamily: _titre,
    fontSize: taillePx,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );
  final texte = base.textTheme
      .apply(fontFamily: _texte)
      .copyWith(
        headlineMedium: titre(taille.titre),
        titleLarge: titre(taille.corps + 4),
        bodyLarge: TextStyle(fontFamily: _texte, fontSize: taille.corps, height: 1.4),
        bodyMedium: TextStyle(fontFamily: _texte, fontSize: taille.corps, height: 1.4),
        labelLarge: libelle,
      )
      .apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);
  final texteCale = _interligne(texte);

  return base.copyWith(
    scaffoldBackgroundColor: cs.surface,
    textTheme: texteCale,
    extensions: [couleurs],
    iconTheme: IconThemeData(color: cs.onSurface, size: taille.icone),
    // Les écrans poussés gardent une AppBar, posée sur le papier comme SimoneEnTete.
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: titre(taille.corps + 4).copyWith(color: cs.onSurface),
      shape: Border(bottom: BorderSide(color: cs.outlineVariant, width: 3)),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: TextStyle(color: cs.onSurfaceVariant),
      floatingLabelStyle: TextStyle(
        color: cs.primary,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: TextStyle(color: cs.onSurfaceVariant),
      prefixIconColor: cs.onSurfaceVariant,
      suffixIconColor: cs.onSurfaceVariant,
      border: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.outline, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.outline, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.onSurface, width: 3),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.error, width: 2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: r8,
        borderSide: BorderSide(color: cs.error, width: 3),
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

/// Donne un interligne fixe (1,25) aux styles qui n'en ont pas.
///
/// Sans lui, la hauteur d'une ligne vient des métriques de la police : 1,3 pour
/// Atkinson, 1,45 pour Garet, contre 1,17 pour Roboto. Les écrans calibrés au
/// pixel (l'accueil de l'app Aîné sur 375 x 667) débordaient.
TextTheme _interligne(TextTheme t) {
  TextStyle? cale(TextStyle? s) => s?.height == null ? s?.copyWith(height: 1.25) : s;
  return t.copyWith(
    displayLarge: cale(t.displayLarge),
    displayMedium: cale(t.displayMedium),
    displaySmall: cale(t.displaySmall),
    headlineLarge: cale(t.headlineLarge),
    headlineMedium: cale(t.headlineMedium),
    headlineSmall: cale(t.headlineSmall),
    titleLarge: cale(t.titleLarge),
    titleMedium: cale(t.titleMedium),
    titleSmall: cale(t.titleSmall),
    bodyLarge: cale(t.bodyLarge),
    bodyMedium: cale(t.bodyMedium),
    bodySmall: cale(t.bodySmall),
    labelLarge: cale(t.labelLarge),
    labelMedium: cale(t.labelMedium),
    labelSmall: cale(t.labelSmall),
  );
}
