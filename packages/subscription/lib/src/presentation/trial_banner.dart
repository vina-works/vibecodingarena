import 'package:flutter/material.dart';

/// La phrase du bandeau, au tutoiement : seule la famille le voit, jamais le compte Aîné.
String trialBannerText(int daysLeft) => "Il te reste $daysLeft ${daysLeft == 1 ? 'jour' : 'jours'} d'essai";

/// Bandeau « Il te reste N jours d'essai », à poser en haut de n'importe quel écran
/// tant que l'essai court (voir « Essai » dans le glossaire).
class TrialBanner extends StatelessWidget {
  const TrialBanner({super.key, required this.daysLeft});

  final int daysLeft;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = trialBannerText(daysLeft);
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
        child: Text(
          text,
          style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
