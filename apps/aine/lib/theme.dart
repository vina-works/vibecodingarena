import 'package:flutter/material.dart';

/// Agrandissement minimal du texte. La personne aidée lit souvent mal les
/// petits caractères : on part de 130 %, et on garde plus si son téléphone
/// est déjà réglé plus grand.
const double minTextScale = 1.3;

/// Hauteur minimale d'un bouton, bien au-dessus des 48 px recommandés, pour
/// un doigt moins précis.
const double minTapTarget = 64;

/// Thème à fort contraste et à grandes cibles tactiles.
ThemeData readableTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: Colors.indigo,
    contrastLevel: 1,
  );
  const buttonSize = Size(minTapTarget, minTapTarget);
  const buttonText = TextStyle(fontSize: 20, fontWeight: FontWeight.w600);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: buttonText,
        side: BorderSide(color: colors.onSurface, width: 2),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: buttonSize,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: buttonSize, iconSize: 32),
    ),
  );
}

/// Applique [minTextScale] à tout l'arbre, sans réduire un réglage système
/// déjà plus grand.
class ReadableTextScale extends StatelessWidget {
  const ReadableTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: media.textScaler.clamp(minScaleFactor: minTextScale),
      ),
      child: child,
    );
  }
}
