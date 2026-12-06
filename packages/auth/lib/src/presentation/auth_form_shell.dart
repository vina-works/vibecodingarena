import 'package:flutter/material.dart';

import 'auth_brand.dart';

/// Cadre commun des écrans d'authentification : marque, carte de formulaire,
/// messages d'état et action secondaire.
///
/// Repose sur les widgets Material 3 thématisés par le design system de l'app
/// (`Card`, `ColorScheme`, `TextTheme`) sans importer de thème propre.
class AuthFormShell extends StatelessWidget {
  const AuthFormShell({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.error,
    this.info,
    this.brand,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final String? error;
  final String? info;

  /// Nom et logo de l'app, au-dessus de la carte.
  final AuthBrand? brand;

  /// Action secondaire affichée sous la carte (changement de mode, retour).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (brand != null) ...[
                    ExcludeSemantics(child: Center(child: brand!.logo)),
                    const SizedBox(height: 8),
                    Text(
                      brand!.name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              subtitle!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          ...children,
                          if (error != null) ...[
                            const SizedBox(height: 12),
                            _FeedbackBanner(
                              message: error!,
                              icon: Icons.error_outline,
                              background: cs.errorContainer,
                              foreground: cs.onErrorContainer,
                              border: cs.error,
                            ),
                          ],
                          if (info != null) ...[
                            const SizedBox(height: 12),
                            _FeedbackBanner(
                              message: info!,
                              icon: Icons.check_circle_outline,
                              background: cs.primaryContainer,
                              foreground: cs.onPrimaryContainer,
                              border: cs.primary,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (footer != null) ...[
                    const SizedBox(height: 12),
                    footer!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.message,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.border,
  });

  final String message;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, color: foreground, size: 20),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
