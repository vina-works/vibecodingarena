import 'package:flutter/material.dart';

import 'sos_contact.dart';

const sosButtonLabel = 'Appeler';
const sosNoSharedNumberMessage =
    "Votre aidant principal n'a pas partagé son numéro. Demandez à votre "
    'famille de le faire depuis son application.';

/// Le grand bouton rouge de l'accueil.
class SosButton extends StatelessWidget {
  const SosButton({
    super.key,
    required this.contact,
    required this.onPressed,
  });

  final SosContact? contact;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.call, size: 48),
      label: const Text(sosButtonLabel),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(112),
        backgroundColor: colorScheme.error,
        foregroundColor: colorScheme.onError,
        disabledBackgroundColor: colorScheme.error.withValues(alpha: 0.6),
        disabledForegroundColor: colorScheme.onError,
        textStyle: const TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
