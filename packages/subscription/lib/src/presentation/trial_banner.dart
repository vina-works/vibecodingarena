import 'package:flutter/material.dart';

/// La phrase du bandeau. [elder] : le compte Aîné se lit au vouvoiement.
String trialBannerText(int daysLeft, {bool elder = false}) =>
    "Il ${elder ? 'vous' : 'te'} reste $daysLeft ${daysLeft == 1 ? 'jour' : 'jours'} d'essai";

/// Bandeau « Il te reste N jours d'essai », à poser en haut de n'importe quel écran
/// tant que l'essai court (voir « Essai » dans le glossaire).
class TrialBanner extends StatelessWidget {
  const TrialBanner({super.key, required this.daysLeft, this.elder = false});

  final int daysLeft;
  final bool elder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = trialBannerText(daysLeft, elder: elder);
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
