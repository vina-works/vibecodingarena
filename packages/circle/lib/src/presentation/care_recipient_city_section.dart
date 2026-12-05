import 'package:flutter/material.dart';

import '../domain/entities/care_recipient.dart';
import '../domain/usecases/update_care_recipient_city.dart';

/// La ville du proche choisi, que tout membre du cercle modifie ou efface.
/// Le parent lui donne une `key` par personne aidée : changer de proche repart
/// de la ville enregistrée.
class CareRecipientCitySection extends StatefulWidget {
  const CareRecipientCitySection({
    super.key,
    required this.careRecipient,
    required this.updateCareRecipientCity,
    required this.onSaved,
  });

  final CareRecipient careRecipient;
  final UpdateCareRecipientCity updateCareRecipientCity;

  /// Prévient le parent que la fiche a changé, pour qu'il recharge la liste.
  final ValueChanged<CareRecipient> onSaved;

  @override
  State<CareRecipientCitySection> createState() => _CareRecipientCitySectionState();
}

class _CareRecipientCitySectionState extends State<CareRecipientCitySection> {
  late final _city = TextEditingController(text: widget.careRecipient.city ?? '');
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await widget.updateCareRecipientCity(careRecipientId: widget.careRecipient.id, city: _city.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    res.when(
      ok: (updated) {
        _city.text = updated.city ?? '';
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(updated.city == null ? 'Ville effacée.' : 'Ville enregistrée.')),
        );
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
        Text('La ville de ${widget.careRecipient.fullName}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _city,
          enabled: !_submitting,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitting ? null : _save(),
          decoration: const InputDecoration(
            labelText: 'Ville de ton proche',
            helperText: 'Facultatif. Laisse vide pour effacer la ville.',
          ),
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _submitting ? null : _save,
            child: const Text('Enregistrer la ville'),
          ),
        ),
      ],
    );
  }
}
