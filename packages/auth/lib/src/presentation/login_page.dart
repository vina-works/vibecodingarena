import 'package:flutter/material.dart';

import 'auth_brand.dart';
import 'auth_controller.dart';
import 'auth_form_shell.dart';

enum _Mode { signIn, signUp, forgot }

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.controller,
    this.showSignUp = true,
    this.brand,
  });

  final AuthController controller;

  /// Faux : le lien vers l'inscription disparaît (voir `AuthGate.showSignUp`).
  final bool showSignUp;

  /// Voir `AuthGate.brand`.
  final AuthBrand? brand;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  _Mode _mode = _Mode.signIn;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  void _setMode(_Mode mode) {
    widget.controller.error = null;
    widget.controller.info = null;
    setState(() => _mode = mode);
  }

  Future<void> _submit() async {
    final c = widget.controller;
    switch (_mode) {
      case _Mode.signIn:
        await c.signIn(_email.text, _password.text);
      case _Mode.signUp:
        await c.signUp(_email.text, _password.text, _name.text);
      case _Mode.forgot:
        await c.requestPasswordReset(_email.text);
        return;
    }
    // Un mot de passe refusé ne reste pas à l'écran ; l'e-mail, lui, est gardé.
    if (mounted && c.error != null) _password.clear();
  }

  String get _title => switch (_mode) {
        _Mode.signIn => 'Connexion',
        _Mode.signUp => 'Créer un compte',
        _Mode.forgot => 'Mot de passe oublié',
      };

  String get _submitLabel => switch (_mode) {
        _Mode.signIn => 'Se connecter',
        _Mode.signUp => "S'inscrire",
        _Mode.forgot => 'Envoyer le lien',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final showPassword = _mode != _Mode.forgot;
        return AuthFormShell(
          brand: widget.brand,
          title: _title,
          error: c.error,
          info: c.info,
          children: [
            if (_mode == _Mode.forgot)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(c.texts.forgotPrompt),
              ),
            if (_mode == _Mode.signUp) ...[
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Pseudo'),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'E-mail'),
              onSubmitted: showPassword ? null : (_) => _submit(),
            ),
            if (showPassword) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Mot de passe'),
                onSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: c.busy ? null : _submit,
              child: Text(_submitLabel),
            ),
            if (_mode == _Mode.signIn)
              TextButton(
                onPressed: c.busy ? null : () => _setMode(_Mode.forgot),
                child: const Text('Mot de passe oublié ?'),
              ),
            if (_mode != _Mode.signIn || widget.showSignUp)
              TextButton(
                onPressed: c.busy
                    ? null
                    : () => _setMode(
                          _mode == _Mode.signIn ? _Mode.signUp : _Mode.signIn,
                        ),
                child: Text(
                  switch (_mode) {
                    _Mode.signIn => "Pas encore de compte ? S'inscrire",
                    _Mode.signUp => "J'ai déjà un compte",
                    _Mode.forgot => 'Retour à la connexion',
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
