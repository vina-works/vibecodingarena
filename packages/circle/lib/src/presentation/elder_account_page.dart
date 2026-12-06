import 'package:flutter/material.dart';

import '../domain/usecases/create_elder_account.dart';

/// Formulaire de l'aidant principal pour créer le compte Aîné de la personne aidée.
/// Le mot de passe est effacé dès que l'envoi revient, succès ou erreur.
class ElderAccountPage extends StatefulWidget {
  const ElderAccountPage(
      {super.key, required this.careRecipientId, required this.careRecipientName, required this.createElderAccount});

  final String careRecipientId;
  final String careRecipientName;
  final CreateElderAccount createElderAccount;

  @override
  State<ElderAccountPage> createState() => _ElderAccountPageState();
}

class _ElderAccountPageState extends State<ElderAccountPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _submitting = false;
  bool _created = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await widget.createElderAccount(
      careRecipientId: widget.careRecipientId,
      email: _email.text,
      password: _password.text,
    );
    // Page quittée pendant l'envoi : le contrôleur est déjà libéré, et le mot de passe avec lui.
    if (!mounted) return;
    _password.clear();
    setState(() {
      _submitting = false;
      _showPassword = false;
      res.when(ok: (_) => _created = true, err: (error) => _error = error.message);
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.careRecipientName;
    return Scaffold(
      appBar: AppBar(title: Text('Compte Aîné de $name')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: _created
            ? [
                Semantics(
                  liveRegion: true,
                  child: Text('Le compte Aîné de $name est créé. Transmets-lui son adresse e-mail et son mot de passe.'),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Fermer')),
              ]
            : [
                TextField(
                  controller: _email,
                  enabled: !_submitting,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  // `null`, pas la liste vide par défaut : seul `null` sort le champ de l'autofill. Ces
                  // identifiants sont ceux de l'Aîné, le trousseau de l'aidant ne doit pas les enregistrer.
                  autofillHints: null,
                  decoration: const InputDecoration(labelText: 'Adresse e-mail de ton proche'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _password,
                  enabled: !_submitting,
                  obscureText: !_showPassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: null,
                  onSubmitted: (_) => _submitting ? null : _submit(),
                  decoration: InputDecoration(
                    labelText: 'Mot de passe à lui transmettre',
                    helperText: 'Au moins $elderPasswordMinLength caractères.',
                    suffixIcon: IconButton(
                      tooltip: _showPassword ? 'Masquer le mot de passe' : 'Afficher le mot de passe',
                      icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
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
                const SizedBox(height: 12),
                FilledButton(onPressed: _submitting ? null : _submit, child: const Text('Créer le compte')),
              ],
      ),
    );
  }
}
