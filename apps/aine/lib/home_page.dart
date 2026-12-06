import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_journal/vca_journal.dart';

import 'recap_player.dart';
import 'speech.dart';

import 'sos/place_sos_call.dart';
import 'sos/sos_button.dart';
import 'sos/sos_contact.dart';

/// Phrase montrée quand aucune fiche n'est liée au compte : c'est la famille qui
/// crée le compte Aîné et le relie à la personne aidée, depuis l'app Famille.
const noLinkedCareRecipientMessage =
    "Ton compte n'est pas encore prêt. Demande à ta famille de le relier depuis "
    'son application.';

/// Accueil de la personne aidée, en une colonne : la salutation, le récap vocal,
/// la proposition d'activité en cours, l'accès aux nouvelles, le bouton d'appel
/// de l'aidant toujours en bas, puis de quoi se déconnecter.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.getLinkedCareRecipient,
    required this.getDailyRecap,
    required this.speech,
    required this.loadProposal,
    required this.answerProposal,
    required this.loadElderJournal,
    required this.getSosContact,
    required this.placeSosCall,
    this.documentPage,
  });

  final AuthController controller;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;
  final LoadElderJournal loadElderJournal;
  final GetSosContact getSosContact;
  final PlaceSosCall placeSosCall;
  final WidgetBuilder? documentPage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppLifecycleListener _lifecycleListener;

  bool _loading = true;
  CareRecipient? _careRecipient;
  String? _loadError;

  bool _loadingSos = true;
  SosContact? _sosContact;
  String? _sosError;
  String? _callError;

  /// Un appel est en route : un second appui ne doit pas en lancer un autre.
  bool _calling = false;

  // Chargé une fois ici, pas dans build : l'AuthGate reconstruit l'accueil à
  // chaque changement du contrôleur (pendant la déconnexion, par exemple).
  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _reloadSosOnResume);
    _load();
    _loadSos();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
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

  Future<void> _loadSos() async {
    setState(() {
      _loadingSos = true;
      _sosError = null;
      _callError = null;
    });
    final res = await widget.getSosContact();
    if (!mounted) return;
    setState(() {
      _loadingSos = false;
      res.when(
        ok: (contact) {
          _sosContact = contact;
          _sosError = null;
        },
        err: (error) {
          _sosContact = null;
          _sosError = error.message;
        },
      );
    });
  }

  Future<void> _reloadSosOnResume() async {
    final res = await widget.getSosContact();
    if (!mounted) return;
    setState(() {
      res.when(
        ok: (contact) {
          _sosContact = contact;
          _sosError = null;
        },
        err: (error) {
          _sosError = error.message;
        },
      );
    });
  }

  Future<void> _callSos() async {
    if (_calling) return;
    final contact = _sosContact;
    if (contact == null) return;
    setState(() {
      _calling = true;
      _callError = null;
    });
    final res = await widget.placeSosCall(contact);
    if (!mounted) return;
    setState(() {
      _calling = false;
      res.when(
        ok: (_) {},
        err: (error) {
          _callError = error.message;
        },
      );
    });
  }

  void _reloadAll() {
    setState(() {
      _callError = null;
    });
    _load();
    _loadSos();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;

    if (!_loading && _loadError == null && _careRecipient != null) {
      final name = _careRecipient!.fullName.trim();
      // L'appel et la déconnexion restent ancrés en bas ; le reste défile si le
      // récap, la proposition et les nouvelles dépassent la hauteur disponible.
      final content = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _linkedContent(theme, name),
                ),
              ),
            ),
            ..._sos(theme),
            if (_sosError != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: FilledButton.icon(
                  onPressed: _loadSos,
                  icon: const Icon(Icons.refresh, size: 32),
                  label: const Text('Réessayer'),
                ),
              ),
            const SizedBox(height: 16),
            ..._signOut(theme, controller),
          ],
        ),
      );
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: content),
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
                  const SizedBox(height: 32),
                  ..._sos(theme),
                  if (_loadError != null || _sosError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: FilledButton.icon(
                        onPressed: _reloadAll,
                        icon: const Icon(Icons.refresh, size: 32),
                        label: const Text('Réessayer'),
                      ),
                    ),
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

  /// Le contenu défilant de l'accueil quand la fiche est liée : la salutation,
  /// le récap, la proposition en cours et l'accès aux nouvelles. L'appel et la
  /// déconnexion restent ancrés sous ce bloc.
  List<Widget> _linkedContent(ThemeData theme, String name) {
    final panel = ProposalPanel(
      careRecipientId: _careRecipient!.id,
      loadProposal: widget.loadProposal,
      answerProposal: widget.answerProposal,
    );
    return [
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
      RecapPlayer(
        careRecipientId: _careRecipient!.id,
        getDailyRecap: widget.getDailyRecap,
        speech: widget.speech,
      ),
      const SizedBox(height: 8),
      SizedBox(height: 340, child: panel),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ElderJournalPage(
                careRecipientId: _careRecipient!.id,
                loadElderJournal: widget.loadElderJournal,
              ),
            ),
          );
        },
        icon: const Icon(Icons.newspaper, size: 32),
        label: const Text('Les nouvelles'),
      ),
      if (widget.documentPage case final documentPage?) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: documentPage));
          },
          icon: const Icon(Icons.document_scanner, size: 32),
          label: const Text('Lire un document'),
        ),
      ],
    ];
  }

  /// Le grand bouton d'appel et ce qu'il faut lire autour : le nom appelé,
  /// l'absence de numéro partagé, les deux erreurs possibles.
  List<Widget> _sos(ThemeData theme) => [
    SosButton(
      contact: _sosContact,
      onPressed: (!_loadingSos && _sosContact != null && !_calling)
          ? _callSos
          : null,
    ),
    if (_sosContact != null)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(
          'Tu appelles ${_sosContact!.name}',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
      ),
    if (_careRecipient != null &&
        !_loadingSos &&
        _sosContact == null &&
        _sosError == null)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Semantics(
          liveRegion: true,
          child: Text(
            sosNoSharedNumberMessage,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
      ),
    if (_sosError case final error?)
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
    if (_callError case final error?)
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
    final message =
        _loadError ??
        (_careRecipient == null ? noLinkedCareRecipientMessage : null);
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
              color: _loadError == null
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.error,
            ),
          ),
        ),
      ],
    ];
  }
}
