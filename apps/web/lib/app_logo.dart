import 'package:flutter/material.dart';

/// Icône de l'app, montrée au-dessus des champs de connexion et dans
/// l'en-tête. Le nom de l'app est toujours écrit à côté : l'image est décorative.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 56});

  /// Côté de l'image : 56 sur l'écran de connexion, moins dans l'en-tête.
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 12 / 56),
      child: Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        excludeFromSemantics: true,
      ),
    );
  }
}
