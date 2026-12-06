import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient_interests.dart';
import '../domain/usecases/create_care_recipient.dart';
import 'care_recipient_interests_field.dart';

class AddCareRecipientSheet extends StatefulWidget {
  const AddCareRecipientSheet({
    super.key,
    required this.createCareRecipient,
    required this.onCreationError,
  });

  final CreateCareRecipient createCareRecipient;
  final VoidCallback onCreationError;

  @override
  State<AddCareRecipientSheet> createState() => _AddCareRecipientSheetState();
}

class _AddCareRecipientSheetState extends State<AddCareRecipientSheet> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _interestDraft = TextEditingController();
  var _interests = <String>[];
  String? _interestError;

  bool _submitting = false;
  String? _formError;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _interestDraft.dispose();
    super.dispose();
  }

  /// L'erreur parlait de la saisie d'avant : on la retire dès qu'on retape.
  void _clearFormError() {
    if (_formError != null) setState(() => _formError = null);
  }

  void _addInterest() {
    switch (addCareRecipientInterest(_interests, _interestDraft.text)) {
      case Ok(:final value):
        setState(() {
          _interests = value;
          _interestError = null;
        });
        _interestDraft.clear();
      case Err(:final error):
        setState(() => _interestError = error.message);
    }
  }

  Future<void> _create() async {
    if (_submitting) return;
    final List<String> interests;
    switch (interestsWithDraft(_interests, _interestDraft.text)) {
      case Ok(:final value):
        interests = value;
      case Err(:final error):
        setState(() => _interestError = error.message);
        return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _interestError = null;
    });
    final res = await widget.createCareRecipient(
      fullName: _name.text,
      city: _city.text,
      interests: interests,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    res.when(
      ok: (created) => Navigator.of(context).pop(created),
      err: (error) {
        setState(() => _formError = error.message);
        // Une création à moitié faite laisse un proche en base : la liste doit le
        // montrer, sinon on le recrée.
        if (error.code != AppErrorCode.validation) widget.onCreationError();
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Ajouter un proche',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text('Un cercle sera créé pour ce proche.'),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_submitting,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _clearFormError(),
                decoration: const InputDecoration(
                  labelText: 'Nom de ton proche',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _city,
                enabled: !_submitting,
                textInputAction: TextInputAction.done,
                onChanged: (_) => _clearFormError(),
                onSubmitted: (_) => _submitting ? null : _create(),
                decoration: const InputDecoration(
                  labelText: 'Ville de ton proche (facultatif)',
                ),
              ),
              const SizedBox(height: 8),
              CareRecipientInterestsField(
                interests: _interests,
                draft: _interestDraft,
                enabled: !_submitting,
                error: _interestError,
                onAdd: _addInterest,
                // Comme dans la section : l'erreur parlait de la liste d'avant.
                onRemove: (interest) => setState(() {
                  _interests = [..._interests]..remove(interest);
                  _interestError = null;
                }),
              ),
              if (_formError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _submitting ? null : _create,
                child: const Text('Créer le cercle'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
