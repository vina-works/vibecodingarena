import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'extension.dart';

/// Le symbole Simone : trois arcs coupés dans l'axe du centre, écartés de 8°,
/// autour d'un point. Ses couleurs viennent de [SimoneCouleurs] : en sombre,
/// il passe en monochrome papier, comme le veulent les règles du logo.
class SimoneSymbole extends StatelessWidget {
  const SimoneSymbole({super.key, this.taille = 60});

  /// Côté du carré qui contient le symbole, en pixels logiques.
  final double taille;

  @override
  Widget build(BuildContext context) {
    final couleurs =
        Theme.of(context).extension<SimoneCouleurs>() ?? SimoneCouleurs.clair;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(taille),
        painter: _SymbolePeintre(couleurs.logoArcs, couleurs.logoPoint),
      ),
    );
  }
}

class _SymbolePeintre extends CustomPainter {
  _SymbolePeintre(this.arcs, this.point);

  final List<Color> arcs;
  final Color point;

  // Mesures du symbole validé, sur un rayon extérieur de 512 : anneau de 360,7 à 512, point de 128.
  static const _interieur = 360.7 / 512;
  static const _point = 128 / 512;

  // Chaque arc couvre 112°, séparé du suivant par 8°. Le premier part de -86° (0° = 3 h).
  static const _depart = -86.0;
  static const _ouverture = 112.0;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final centre = size.center(Offset.zero);
    final epaisseur = r * (1 - _interieur);
    final rect = Rect.fromCircle(center: centre, radius: r - epaisseur / 2);
    double rad(double deg) => deg * math.pi / 180;
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(
        rect,
        rad(_depart + i * 120),
        rad(_ouverture),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = epaisseur
          ..strokeCap = StrokeCap.butt
          ..color = arcs[i % arcs.length],
      );
    }
    canvas.drawCircle(centre, r * _point, Paint()..color = point);
  }

  @override
  bool shouldRepaint(_SymbolePeintre old) =>
      old.point != point || old.arcs != arcs;
}
