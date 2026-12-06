import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';

/// Phrase montrée quand aucune fiche n'est liée au compte : c'est la famille qui
/// crée le compte Aîné et le relie à la personne aidée, depuis l'app Famille.
const noLinkedCareRecipientMessage =
    "Ton compte n'est pas encore prêt. Demande à ta famille de le relier depuis "
    'son application.';

/// Accueil de la personne aidée : une salutation et de quoi se déconnecter,
/// rien d'autre à lire ni à faire défiler.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.getLinkedCareRecipient,
    required this.loadProposal,
    required this.answerProposal,
  });

  final AuthController controller;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _loading = true;
  CareRecipient? _careRecipient;
  String? _loadError;

  // Chargé une fois ici, pas dans build : l'AuthGate reconstruit l'accueil à
  // chaque changement du contrôleur (pendant la déconnexion, par exemple).
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final res = await widget.getLinkedCareRecipient();
    if (!mounted) return;
    setState(() {
      _loading = false;
      res.when(
        ok: (careRecipient) => _careRecipient = careRecipient,
        err: (error) => _loadError = error.message,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;

    if (!_loading && _loadError == null && _careRecipient != null) {
      final name = _careRecipient!.fullName.trim();
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        name.isEmpty ? 'Bonjour' : 'Bonjour $name',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ProposalPanel(
                        careRecipientId: _careRecipient!.id,
                        loadProposal: widget.loadProposal,
                        answerProposal: widget.answerProposal,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ..._signOut(theme, controller),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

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
                  ..._greeting(theme),
                  const SizedBox(height: 48),
                  ..._signOut(theme, controller),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Le bouton de déconnexion et son message d'échec. Les deux écrans de
  /// l'accueil le portent : sans lui, la personne aidée resterait bloquée.
  List<Widget> _signOut(ThemeData theme, AuthController controller) => [
        OutlinedButton.icon(
          onPressed: controller.busy ? null : controller.signOut,
          icon: const Icon(Icons.logout, size: 32),
          label: const Text('Se déconnecter'),
        ),
        // Sans réseau, la déconnexion échoue : sans ce message, le bouton
        // semblerait ne rien faire.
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
      ];

  List<Widget> _greeting(ThemeData theme) {
    if (_loading) {
      return [
        Semantics(
          label: 'Chargement',
          child: const Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final name = _careRecipient?.fullName.trim() ?? '';
    final message = _loadError ?? (_careRecipient == null ? noLinkedCareRecipientMessage : null);
    return [
      Semantics(
        header: true,
        child: Text(
          name.isEmpty ? 'Bonjour' : 'Bonjour $name',
          textAlign: TextAlign.center,
          style: theme.textTheme.displaySmall?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      if (message != null) ...[
        const SizedBox(height: 24),
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              color: _loadError == null ? theme.colorScheme.onSurface : theme.colorScheme.error,
            ),
          ),
        ),
      ],
      if (_loadError != null) ...[
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh, size: 32),
          label: const Text('Réessayer'),
        ),
      ],
    ];
  }
}
