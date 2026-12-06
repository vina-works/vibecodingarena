import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';

import '../domain/entities/task.dart';
import 'task_labels.dart';

/// Puce de statut des cartes de l'Accueil, comme la maquette : forme, mot et
/// couleur ensemble, jamais la couleur seule. Les teintes viennent de
/// [SimoneCouleurs], pour tenir en clair comme en sombre.
class WeekStatusChip extends StatelessWidget {
  const WeekStatusChip({super.key, required this.indication});

  final TaskStatusIndication indication;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<SimoneCouleurs>()!;
    final (Color ink, Color fill, IconData icon) = switch (indication) {
      TaskStatusIndication.nobody => (
        colors.statutPersonne,
        colors.statutPersonneFond,
        Icons.radio_button_unchecked,
      ),
      TaskStatusIndication.waiting => (
        colors.statutAttente,
        colors.statutAttenteFond,
        Icons.contrast,
      ),
      TaskStatusIndication.takenCare ||
      TaskStatusIndication.toDo => (colors.statutOk, colors.statutOkFond, Icons.check_circle),
      TaskStatusIndication.done => (
        theme.colorScheme.onSurfaceVariant,
        theme.colorScheme.surface,
        Icons.check,
      ),
    };
    final label = taskStatusIndicationLabel(indication);
    return Semantics(
      label: 'Statut : $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: ink, width: 2),
          borderRadius: BorderRadius.circular(999),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 12, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: ink),
                const SizedBox(width: 6),
                // Flexible : avec un texte très agrandi, le mot passe à la ligne.
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
