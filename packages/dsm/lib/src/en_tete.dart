import 'package:flutter/material.dart';

/// En-tête d'écran de Simone : un surtitre court, puis le titre en Garet.
///
/// Remplace l'AppBar des onglets (maquette `.s-tete`). Il se pose en haut du
/// corps de l'écran, pas dans `Scaffold.appBar` : le titre peut passer sur
/// deux lignes en grand texte sans être coupé. Il réserve lui-même la place de
/// la barre d'état du téléphone.
class SimoneEnTete extends StatelessWidget {
  const SimoneEnTete({
    super.key,
    required this.titre,
    this.surtitre,
    this.actions = const [],
    this.foret = false,
  });

  /// Le titre de l'écran, lu comme un titre par les lecteurs d'écran.
  final String titre;

  /// La ligne au-dessus du titre : de qui, de quand (« Planning de Robert »).
  final String? surtitre;

  /// Boutons à droite du titre, en général des `IconButton` avec un `tooltip`.
  final List<Widget> actions;

  /// Bande vert forêt (écrans d'accueil), sinon le papier avec un filet en bas.
  final bool foret;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fond = foret ? cs.primary : cs.surface;
    final encre = foret ? cs.onPrimary : cs.onSurface;
    final haut = MediaQuery.paddingOf(context).top;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: fond,
        border: Border(bottom: BorderSide(color: foret ? fond : cs.outlineVariant, width: 3)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, haut + 12, 8, 16),
        child: IconTheme.merge(
          data: IconThemeData(color: encre),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (surtitre != null)
                        Text(
                          surtitre!,
                          style: theme.textTheme.labelLarge!.copyWith(
                            color: foret ? encre : cs.secondary,
                          ),
                        ),
                      Semantics(
                        header: true,
                        child: Text(
                          titre,
                          // Un cran sous le titre de page, comme la maquette (28 px côté famille).
                          style: theme.textTheme.headlineMedium!.copyWith(
                            color: encre,
                            fontSize: theme.textTheme.headlineMedium!.fontSize! - 4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ...actions.map(
                (action) => IconButtonTheme(
                  data: IconButtonThemeData(
                    style: (theme.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (etats) => etats.contains(WidgetState.disabled)
                            ? encre.withValues(alpha: 0.38)
                            : encre,
                      ),
                    ),
                  ),
                  child: action,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
