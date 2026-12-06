import 'package:flutter/material.dart';

/// Couleurs de Simone qui n'ont pas de rôle Material 3 : statuts d'une tâche,
/// couleur de chaque aidant (jauges d'équité) et arcs du symbole.
///
/// Lis-les avec `Theme.of(context).extension<SimoneCouleurs>()!`.
@immutable
class SimoneCouleurs extends ThemeExtension<SimoneCouleurs> {
  const SimoneCouleurs({
    required this.statutPersonne,
    required this.statutPersonneFond,
    required this.statutAttente,
    required this.statutAttenteFond,
    required this.statutOk,
    required this.statutOkFond,
    required this.aidants,
    required this.aidantEteint,
    required this.logoArcs,
    required this.logoPoint,
  });

  /// Personne ne s'en occupe : la tâche attend un volontaire.
  final Color statutPersonne;
  final Color statutPersonneFond;

  /// En attente d'une réponse.
  final Color statutAttente;
  final Color statutAttenteFond;

  /// Quelqu'un s'en occupe.
  final Color statutOk;
  final Color statutOkFond;

  /// Une couleur par aidant, dans l'ordre d'arrivée dans le cercle (7 au plus,
  /// au-delà on recommence).
  final List<Color> aidants;

  /// Part des autres aidants quand on en choisit un dans une jauge.
  final Color aidantEteint;

  /// Les trois arcs du symbole Simone, puis son point central.
  final List<Color> logoArcs;
  final Color logoPoint;

  /// Couleur de l'aidant de rang [rang], compté à partir de 1.
  Color aidant(int rang) => aidants[(rang - 1) % aidants.length];

  static const _aidantsClairs = [
    Color(0xFF24543E),
    Color(0xFFA84B26),
    Color(0xFFA8C3A0),
    Color(0xFF6B4E2E),
    Color(0xFF3C5A73),
    Color(0xFFD9A441),
    Color(0xFF7C7466),
  ];

  static const clair = SimoneCouleurs(
    statutPersonne: Color(0xFF9A2F22),
    statutPersonneFond: Color(0xFFF9E3DE),
    statutAttente: Color(0xFF7A4E00),
    statutAttenteFond: Color(0xFFFBEFD6),
    statutOk: Color(0xFF24543E),
    statutOkFond: Color(0xFFE3EEDD),
    aidants: _aidantsClairs,
    aidantEteint: Color(0xFFECE6DA),
    logoArcs: [Color(0xFF2F6B4F), Color(0xFFA8C3A0), Color(0xFFC8643B)],
    logoPoint: Color(0xFF1F2A2E),
  );

  /// En sombre, le symbole passe en monochrome papier (règles du logo).
  static const sombre = SimoneCouleurs(
    statutPersonne: Color(0xFFF4A79B),
    statutPersonneFond: Color(0xFF3A2421),
    statutAttente: Color(0xFFF2C977),
    statutAttenteFond: Color(0xFF3A3120),
    statutOk: Color(0xFF9CCBB1),
    statutOkFond: Color(0xFF213329),
    aidants: [
      Color(0xFF9CCBB1),
      Color(0xFFE08A62),
      Color(0xFF5E7D5A),
      Color(0xFFC9A57E),
      Color(0xFF8FB0CC),
      Color(0xFFE6BC6A),
      Color(0xFFB8AF9F),
    ],
    aidantEteint: Color(0xFF2F3A37),
    logoArcs: [Color(0xFFF6F1E7), Color(0xFFF6F1E7), Color(0xFFF6F1E7)],
    logoPoint: Color(0xFFF6F1E7),
  );

  static const contraste = SimoneCouleurs(
    statutPersonne: Color(0xFF7A1F15),
    statutPersonneFond: Color(0xFFFFFFFF),
    statutAttente: Color(0xFF5C3A00),
    statutAttenteFond: Color(0xFFFFFFFF),
    statutOk: Color(0xFF1B4A35),
    statutOkFond: Color(0xFFFFFFFF),
    aidants: _aidantsClairs,
    aidantEteint: Color(0xFFFFFFFF),
    logoArcs: [Color(0xFF2F6B4F), Color(0xFFA8C3A0), Color(0xFFC8643B)],
    logoPoint: Color(0xFF000000),
  );

  @override
  SimoneCouleurs copyWith() => this;

  // Les couleurs changent d'un coup au changement de mode : un fondu entre
  // deux palettes donnerait des teintes hors charte.
  @override
  SimoneCouleurs lerp(ThemeExtension<SimoneCouleurs>? other, double t) =>
      other is SimoneCouleurs && t >= 0.5 ? other : this;
}
