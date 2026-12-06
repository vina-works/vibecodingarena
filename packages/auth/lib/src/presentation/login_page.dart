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
  bool _obscurePassword = true;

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
    setState(() {
      _mode = mode;
      _obscurePassword = true;
    });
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

  String? _subtitle(AuthController c) => switch (_mode) {
        _Mode.signIn => null,
        _Mode.signUp => 'Crée ton accès en quelques secondes.',
        _Mode.forgot => c.texts.forgotPrompt,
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
        final cs = Theme.of(context).colorScheme;
        return AuthFormShell(
          brand: widget.brand,
          title: _title,
          subtitle: _subtitle(c),
          error: c.error,
          info: c.info,
          footer: (_mode != _Mode.signIn || widget.showSignUp)
              ? OutlinedButton(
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
                )
              : null,
          children: [
            if (_mode == _Mode.signUp) ...[
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Pseudo',
                  hintText: 'Ex. Antoine',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction:
                  showPassword ? TextInputAction.next : TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'E-mail',
                hintText: 'nom@exemple.fr',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              onSubmitted: showPassword ? null : (_) => _submit(),
            ),
            if (showPassword) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: [
                  _mode == _Mode.signUp
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  helperText:
                      _mode == _Mode.signUp ? '8 caractères minimum' : null,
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
                onSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: c.busy ? null : _submit,
              child: c.busy
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: cs.onPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(_submitLabel),
                      ],
                    )
                  : Text(_submitLabel),
            ),
            if (_mode == _Mode.signIn) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: c.busy ? null : () => _setMode(_Mode.forgot),
                child: const Text('Mot de passe oublié ?'),
              ),
            ],
          ],
        );
      },
    );
  }
}
