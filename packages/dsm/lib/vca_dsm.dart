/// Design system Simone : un seul thème Material 3 pour les trois apps.
///
/// ```dart
/// MaterialApp(theme: buildSimoneTheme(taille: SimoneTaille.famille));
/// ```
library;

export 'src/couleurs.dart'
    show SimoneThemeMode, simoneClair, simoneSombre, simoneContraste;
export 'src/extension.dart' show SimoneCouleurs;
export 'src/taille.dart' show SimoneTaille;
export 'src/theme.dart' show buildSimoneTheme;
export 'src/barre.dart' show SimoneBarre, SimoneDestination;
export 'src/symbole.dart' show SimoneSymbole;
export 'src/en_tete.dart' show SimoneEnTete;
