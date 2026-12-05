import 'package:flutter/material.dart';
import 'package:vca_auth/vca_auth.dart';

/// Accueil de la personne aidée : une salutation et de quoi se déconnecter,
/// rien d'autre à lire ni à faire défiler.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.controller});

  final AuthController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pseudo = controller.profile?.displayName?.trim() ?? '';
    final greeting = pseudo.isEmpty ? 'Bonjour' : 'Bonjour $pseudo';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      greeting,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 48),
                  OutlinedButton.icon(
                    onPressed: controller.busy ? null : controller.signOut,
                    icon: const Icon(Icons.logout, size: 32),
                    label: const Text('Se déconnecter'),
                  ),
                  // Sans réseau, la déconnexion échoue : sans ce message,
                  // le bouton semblerait ne rien faire.
                  if (controller.error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
