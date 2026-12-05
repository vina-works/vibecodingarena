import 'package:flutter/material.dart';

class ActivitiesPage extends StatelessWidget {
  const ActivitiesPage({super.key, required this.careRecipientId});

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  final String? careRecipientId;

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Les activités arrivent ici.'));
  }
}
