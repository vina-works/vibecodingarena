/// Gabarits de Simone : la taille du texte et des cibles change selon qui lit.
///
/// Valeurs du design system (tokens.css, `data-cible`) ; `partenaire` est
/// l'Espace partenaire web, lu à la souris sur grand écran.
enum SimoneTaille {
  /// App famille : texte 20 px, boutons 56 px.
  famille(cible: 56, corps: 20, libelle: 16, titre: 32, icone: 24, barre: 80),

  /// App Aîné : texte 26 px, boutons 84 px.
  senior(cible: 84, corps: 26, libelle: 26, titre: 40, icone: 32, barre: 96),

  /// Réglage « grand texte » : texte 32 px, boutons 96 px.
  grand(cible: 96, corps: 32, libelle: 32, titre: 40, icone: 36, barre: 112),

  /// Espace partenaire web : cibles 48 px, texte 16 px.
  partenaire(
    cible: 48,
    corps: 16,
    libelle: 14,
    titre: 28,
    icone: 24,
    barre: 80,
  );

  const SimoneTaille({
    required this.cible,
    required this.corps,
    required this.libelle,
    required this.titre,
    required this.icone,
    required this.barre,
  });

  /// Hauteur minimale d'un bouton ou d'une ligne touchable.
  final double cible;

  /// Texte courant.
  final double corps;

  /// Texte d'un bouton ou d'un onglet.
  final double libelle;

  /// Titre d'écran.
  final double titre;

  /// Taille d'une icône.
  final double icone;

  /// Hauteur de la barre de navigation du bas.
  final double barre;
}
