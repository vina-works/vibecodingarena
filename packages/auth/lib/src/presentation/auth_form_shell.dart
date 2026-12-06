import 'package:flutter/material.dart';

import 'auth_brand.dart';

/// Cadre commun des écrans d'authentification : titre, champs, messages, actions.
class AuthFormShell extends StatelessWidget {
  const AuthFormShell({
    super.key,
    required this.title,
    required this.children,
    this.error,
    this.info,
    this.brand,
  });

  final String title;
  final List<Widget> children;
  final String? error;
  final String? info;

  /// Nom et logo de l'app, au-dessus du titre.
  final AuthBrand? brand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (brand != null) ...[
                  ExcludeSemantics(child: Center(child: brand!.logo)),
                  const SizedBox(height: 12),
                  Text(
                    brand!.name,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                ],
                Text(title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 16),
                ...children,
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ),
                if (info != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(info!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
