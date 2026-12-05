import 'package:flutter/material.dart';

class CirclePage extends StatelessWidget {
  const CirclePage({super.key, required this.onCareRecipientSelected});

  /// Prévient l'app quand une personne aidée est choisie, pour les onglets Planning et Activités.
  final ValueChanged<String?> onCareRecipientSelected;

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Le cercle familial arrive ici.'));
  }
}
