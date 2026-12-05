import 'package:flutter/material.dart';

import '../domain/entities/task.dart';
import 'task_labels.dart';

/// Couleurs d'une pastille : un point vif et un fond pâle de la même teinte.
typedef TaskStatusColors = ({Color dot, Color background});

/// Rouge pour personne, jaune pour en attente, vert pour pris en charge.
/// « À faire » avec un responsable et « Fait » restent neutres : rien à signaler.
TaskStatusColors taskStatusColors(TaskStatusIndication indication) => switch (indication) {
      TaskStatusIndication.nobody => (dot: const Color(0xFFC62828), background: const Color(0xFFFFEBEE)),
      TaskStatusIndication.waiting => (dot: const Color(0xFFF9A825), background: const Color(0xFFFFF8E1)),
      TaskStatusIndication.takenCare => (dot: const Color(0xFF2E7D32), background: const Color(0xFFE8F5E9)),
      TaskStatusIndication.toDo ||
      TaskStatusIndication.done =>
        (dot: const Color(0xFF757575), background: const Color(0xFFF5F5F5)),
    };

/// Texte foncé sur fond pâle : lisible sur toutes les teintes, jaune compris.
const _textColor = Color(0xDE000000);

/// Pastille de statut d'une tâche : un point de couleur et son libellé.
/// La couleur n'est jamais seule : le libellé est toujours écrit, et lu.
class TaskStatusBadge extends StatelessWidget {
  const TaskStatusBadge({super.key, required this.indication});

  final TaskStatusIndication indication;

  @override
  Widget build(BuildContext context) {
    final label = taskStatusIndicationLabel(indication);
    final colors = taskStatusColors(indication);
    return Semantics(
      label: 'Statut : $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                key: const ValueKey('task-status-dot'),
                decoration: BoxDecoration(color: colors.dot, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 10),
              ),
              const SizedBox(width: 6),
              // Flexible : avec un texte très agrandi, le libellé passe à la ligne
              // au lieu de déborder.
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: _textColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
