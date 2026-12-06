import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient.dart';
import '../domain/entities/care_recipient_interests.dart';
import '../domain/usecases/update_care_recipient_interests.dart';
import 'care_recipient_interests_field.dart';

/// Les centres d'intérêt du proche choisi, que tout membre du cercle modifie.
/// Le parent lui donne une `key` par personne aidée : changer de proche repart
/// des centres d'intérêt enregistrés.
class CareRecipientInterestsSection extends StatefulWidget {
  const CareRecipientInterestsSection({
    super.key,
    required this.careRecipient,
    required this.updateCareRecipientInterests,
    required this.onSaved,
  });

  final CareRecipient careRecipient;
  final UpdateCareRecipientInterests updateCareRecipientInterests;

  /// Prévient le parent que la fiche a changé, pour qu'il recharge la liste.
  final ValueChanged<CareRecipient> onSaved;

  @override
  State<CareRecipientInterestsSection> createState() => _CareRecipientInterestsSectionState();
}

class _CareRecipientInterestsSectionState extends State<CareRecipientInterestsSection> {
  late var _interests = [...widget.careRecipient.interests];
  final _draft = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _add() {
    switch (addCareRecipientInterest(_interests, _draft.text)) {
      case Ok(:final value):
        setState(() {
          _interests = value;
          _error = null;
        });
        _draft.clear();
      case Err(:final error):
        setState(() => _error = error.message);
    }
  }

  // L'erreur affichée parlait de la liste d'avant : retirer une étiquette
  // peut libérer le brouillon ou laisser un doublon persistant.
  void _remove(String interest) => setState(() {
        _interests = [..._interests]..remove(interest);
        _error = switch (interestsWithDraft(_interests, _draft.text)) {
          Ok() => null,
          Err(:final error) => error.message,
        };
      });

  Future<void> _save() async {
    final List<String> interests;
    switch (interestsWithDraft(_interests, _draft.text)) {
      case Ok(:final value):
        interests = value;
      case Err(:final error):
        setState(() => _error = error.message);
        return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await widget.updateCareRecipientInterests(careRecipientId: widget.careRecipient.id, interests: interests);
    if (!mounted) return;
    setState(() => _submitting = false);
    res.when(
      ok: (updated) {
        setState(() => _interests = [...updated.interests]);
        _draft.clear();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(updated.interests.isEmpty ? "Centres d'intérêt effacés." : "Centres d'intérêt enregistrés."),
        ));
        widget.onSaved(updated);
      },
      err: (error) => setState(() => _error = error.message),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("Les centres d'intérêt de ${widget.careRecipient.fullName}",
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        CareRecipientInterestsField(
          interests: _interests,
          draft: _draft,
          enabled: !_submitting,
          error: _error,
          onAdd: _add,
          onRemove: _remove,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _submitting ? null : _save,
            child: const Text("Enregistrer les centres d'intérêt"),
          ),
        ),
      ],
    );
  }
}
