import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient_interests.dart';

/// Les centres d'intérêt en étiquettes : un champ pour en ajouter un, une croix
/// pour en retirer. Le parent garde la liste, le brouillon et l'erreur, pour
/// enregistrer aussi le texte tapé sans avoir appuyé sur « Ajouter ».
class CareRecipientInterestsField extends StatelessWidget {
  const CareRecipientInterestsField({
    super.key,
    required this.interests,
    required this.draft,
    required this.enabled,
    required this.error,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> interests;
  final TextEditingController draft;
  final bool enabled;
  final String? error;
  final VoidCallback onAdd;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (interests.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final interest in interests)
                InputChip(
                  label: Text(interest),
                  isEnabled: enabled,
                  onDeleted: () => onRemove(interest),
                  deleteButtonTooltipMessage: 'Retirer $interest',
                ),
            ],
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: draft,
                enabled: enabled,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => enabled ? onAdd() : null,
                decoration: const InputDecoration(
                  labelText: "Centre d'intérêt à ajouter",
                  helperText: 'Facultatif. Par exemple : Musique, Jeux.',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton(onPressed: enabled ? onAdd : null, child: const Text('Ajouter')),
            ),
          ],
        ),
        if (error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
      ],
    );
  }
}

/// [interests] avec le brouillon en plus s'il n'est pas vide : un texte tapé puis
/// enregistré sans « Ajouter » n'est pas perdu.
Result<List<String>> interestsWithDraft(List<String> interests, String draft) =>
    draft.trim().isEmpty ? Result.ok(interests) : addCareRecipientInterest(interests, draft);
