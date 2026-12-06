import 'package:flutter/material.dart';

/// Icône de l'app, montrée au-dessus des champs de connexion. L'écran porte
/// déjà le nom de l'app en texte : l'image est décorative.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        'assets/logo.png',
        width: 56,
        height: 56,
        excludeFromSemantics: true,
      ),
    );
  }
}
