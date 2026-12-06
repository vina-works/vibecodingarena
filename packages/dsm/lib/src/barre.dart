import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'symbole.dart';

/// Une entrée de [SimoneBarre].
@immutable
class SimoneDestination {
  const SimoneDestination({
    required this.icon,
    this.selectedIcon,
    required this.label,
  });
  final IconData icon;

  /// Icône pleine de l'entrée choisie. Sans elle, [icon] sert aussi.
  final IconData? selectedIcon;

  /// Un mot sous chaque icône, toujours affiché.
  final String label;
}

/// Barre de navigation de Simone, à la place de `NavigationBar` : l'entrée [centre]
/// porte le symbole sur un dôme qui dépasse de la barre (Cercle, app Famille).
/// Sans [centre], barre simple aux couleurs du thème (`navigationBarTheme`).
class SimoneBarre extends StatefulWidget {
  const SimoneBarre({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.centre,
  }) : assert(centre == null || (centre >= 0 && centre < destinations.length));

  final List<SimoneDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// Index de l'entrée posée sur le dôme, avec le symbole à la place de son icône.
  final int? centre;

  /// Le dôme dépasse de 36 px au-dessus de la barre, mesure 96 px de diamètre
  /// et porte un symbole de 60 px.
  static const sortieDome = 36.0;
  static const diametreDome = 96.0;
  static const tailleSymbole = 60.0;

  @override
  State<SimoneBarre> createState() => _SimoneBarreState();
}

class _SimoneBarreState extends State<SimoneBarre>
    with SingleTickerProviderStateMixin {
  // Le tour du symbole montre que le geste est pris, même si l'écran met du temps à venir.
  late final AnimationController _tour;

  @override
  void initState() {
    super.initState();
    _tour = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
  }

  @override
  void dispose() {
    _tour.dispose();
    super.dispose();
  }

  void _choisir(int index) {
    if (index == widget.centre && !MediaQuery.disableAnimationsOf(context)) {
      _tour.forward(from: 0);
    }
    widget.onDestinationSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final nav = theme.navigationBarTheme;
    final hauteur = nav.height ?? 80;
    final sortie = widget.centre == null ? 0.0 : SimoneBarre.sortieDome;
    final basSur = MediaQuery.paddingOf(context).bottom;
    final n = widget.destinations.length;

    return SizedBox(
      height: sortie + hauteur + basSur,
      child: CustomPaint(
        painter: _FondPeintre(
          fond: nav.backgroundColor ?? cs.surfaceContainerLowest,
          trait: cs.onSurface,
          sortie: sortie,
          centre: widget.centre == null ? null : (widget.centre! + 0.5) / n,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: basSur),
          child: Semantics(
            role: SemanticsRole.tabBar,
            container: true,
            explicitChildNodes: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(child: _entree(context, i, hauteur, sortie)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entree(BuildContext context, int i, double hauteur, double sortie) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final nav = theme.navigationBarTheme;
    final d = widget.destinations[i];
    final choisi = i == widget.selectedIndex;
    final etats = {if (choisi) WidgetState.selected};
    final icone =
        nav.iconTheme?.resolve(etats) ??
        IconThemeData(color: cs.onSurface, size: 24);
    final libelle =
        (nav.labelTextStyle?.resolve(etats) ??
                theme.textTheme.labelMedium ??
                const TextStyle())
            .copyWith(
              fontWeight: choisi ? FontWeight.w800 : null,
              color: cs.onSurface,
            );
    final estCentre = i == widget.centre;

    final Widget haut;
    if (estCentre) {
      // Le symbole se centre dans le dôme. Choisi, rien ne passe derrière lui :
      // seul le libellé passe en gras.
      haut = RotationTransition(
        turns: CurvedAnimation(parent: _tour, curve: const Cubic(.3, 0, .2, 1)),
        child: const SimoneSymbole(taille: SimoneBarre.tailleSymbole),
      );
    } else {
      final cote = math.max(icone.size ?? 24, 24.0);
      haut = Container(
        width: cote + 40,
        height: cote + 8,
        decoration: ShapeDecoration(
          shape: nav.indicatorShape ?? const StadiumBorder(),
          color: choisi ? nav.indicatorColor ?? cs.secondaryContainer : null,
        ),
        child: IconTheme(
          data: icone,
          child: Icon(choisi ? d.selectedIcon ?? d.icon : d.icon),
        ),
      );
    }

    return Semantics(
      container: true,
      role: SemanticsRole.tab,
      button: true,
      selected: choisi,
      label: d.label,
      onTap: () => _choisir(i),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _choisir(i),
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: EdgeInsets.only(top: estCentre ? 0 : sortie + 6, bottom: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Le symbole se centre dans le cercle du dôme ; le haut du dôme reste
              // dans la zone de toucher de l'entrée centrale.
              if (estCentre) ...[
                const SizedBox(
                  height:
                      SimoneBarre.diametreDome / 2 -
                      SimoneBarre.tailleSymbole / 2,
                ),
                haut,
                const Spacer(),
              ] else ...[
                haut,
                const SizedBox(height: 4),
              ],
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(d.label, style: libelle, maxLines: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fond et trait du haut de la barre. Avec un dôme, le trait suit l'arc,
/// relié à la ligne par deux congés arrondis : le contour reste continu.
class _FondPeintre extends CustomPainter {
  _FondPeintre({
    required this.fond,
    required this.trait,
    required this.sortie,
    required this.centre,
  });

  final Color fond;
  final Color trait;
  final double sortie;

  /// Position du dôme en fraction de la largeur, ou null sans dôme.
  final double? centre;

  static const _bordure = 3.0;
  static const _conge = 10.0;

  Path _contour(Size size) {
    final ly = sortie + _bordure / 2;
    final p = Path()..moveTo(0, ly);
    final c = centre;
    if (c != null) {
      final cx = c * size.width;
      const r = SimoneBarre.diametreDome / 2 - _bordure / 2;
      const cy = _bordure / 2 + r;
      final fy = ly - _conge;
      final fx = math.sqrt(math.pow(r + _conge, 2) - math.pow(cy - fy, 2));
      const k = r / (r + _conge);
      final tx = fx * k;
      final ty = cy + (fy - cy) * k;
      p
        ..lineTo(cx - fx, ly)
        ..arcToPoint(
          Offset(cx - tx, ty),
          radius: const Radius.circular(_conge),
          clockwise: false,
        )
        ..arcToPoint(Offset(cx + tx, ty), radius: const Radius.circular(r))
        ..arcToPoint(
          Offset(cx + fx, ly),
          radius: const Radius.circular(_conge),
          clockwise: false,
        );
    }
    return p..lineTo(size.width, ly);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final contour = _contour(size);
    final plein = Path.from(contour)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(plein, Paint()..color = fond);
    canvas.drawPath(
      contour,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _bordure
        ..color = trait,
    );
  }

  @override
  bool shouldRepaint(_FondPeintre old) =>
      (old.fond, old.trait, old.sortie, old.centre) !=
      (fond, trait, sortie, centre);
}
