import 'package:flutter/material.dart';

import 'auth_brand.dart';
import 'auth_controller.dart';
import 'auth_form_shell.dart';

/// Affiché après un clic sur le lien de récupération reçu par e-mail.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key, required this.controller, this.brand});

  final AuthController controller;

  /// Voir `AuthGate.brand`.
  final AuthBrand? brand;

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() =>
      widget.controller.updatePassword(_password.text, _confirmation.text);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        return AuthFormShell(
          brand: widget.brand,
          title: 'Nouveau mot de passe',
          error: c.error,
          info: c.info,
          footer: OutlinedButton(
            onPressed: c.busy ? null : c.cancelRecovery,
            child: const Text('Annuler'),
          ),
          children: [
            TextField(
              controller: _password,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Nouveau mot de passe',
                helperText: '8 caractères minimum',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Afficher le mot de passe'
                      : 'Masquer le mot de passe',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmation,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(
                labelText: 'Confirmation',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: c.busy ? null : _submit,
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );
  }
}
