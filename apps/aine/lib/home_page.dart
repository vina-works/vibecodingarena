import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_subscription/vca_subscription.dart';

import 'document_picker.dart';
import 'document_reader_page.dart';
import 'elder_error_message.dart';
import 'latest_monthly_recap_card.dart';
import 'recap_player.dart';
import 'sos/place_sos_call.dart';
import 'sos/sos_button.dart';
import 'sos/sos_contact.dart';
import 'speech.dart';
import 'today_date_header.dart';
import 'today_moments.dart';

/// Phrase montrée quand aucune fiche n'est liée au compte : c'est la famille qui
/// crée le compte Aîné et le relie à la personne aidée, depuis l'app Famille.
const noLinkedCareRecipientMessage =
    "Votre compte n'est pas encore prêt. Demandez à votre famille de le relier "
    'depuis son application.';

/// Phrase montrée quand « Vérifier à nouveau » ne peut pas lire l'abonnement.
const _accessCheckFailed =
    "Nous n'avons pas pu vérifier votre accès. Réessayez dans un instant.";

/// Accueil de la personne aidée, en une colonne : la date du jour, la proposition
/// d'activité en cours, l'accès aux nouvelles, les prochaines visites, le
/// dernier Carnet du mois et la lecture d'un document (si le service OCR est
/// configuré), le bouton d'appel de l'aidant toujours en bas, puis de quoi se
/// déconnecter.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.getLinkedCareRecipient,
    required this.getDailyRecap,
    required this.speech,
    required this.loadProposal,
    required this.answerProposal,
    required this.listUpcomingVisits,
    this.listTodayAgenda,
    this.cancelVisit,
    required this.loadElderJournal,
    required this.getSosContact,
    required this.placeSosCall,
    required this.listMonthlyRecaps,
    required this.getRecapDownloadUrl,
    required this.subscription,
    required this.openPdf,
    this.extractDocumentText,
    this.pickDocument,
  });

  final AuthController controller;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;
  final ListUpcomingVisits listUpcomingVisits;
  final ListTodayAgenda? listTodayAgenda;
  final CancelVisit? cancelVisit;
  final LoadElderJournal loadElderJournal;
  final GetSosContact getSosContact;
  final PlaceSosCall placeSosCall;
  final ListMonthlyRecaps listMonthlyRecaps;
  final GetRecapDownloadUrl getRecapDownloadUrl;
  final SubscriptionFeature subscription;
  final OpenRecapUrl openPdf;

  /// Les deux ensemble, ou aucun : sans eux, pas de bouton « Lire un document ».
  final ExtractTextFromImage? extractDocumentText;
  final PickDocumentImage? pickDocument;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppLifecycleListener _lifecycleListener;

  /// Partagé par la zone qui défile et sa barre : sans lui, la barre ne trouve pas son défilement.
  final _scrollController = ScrollController();

  bool _loading = true;
  CareRecipient? _careRecipient;

  /// Monte quand une visite vient d'être annulée : « Aujourd'hui » se relit.
  int _visitsCancelled = 0;
  String? _loadError;

  /// Vrai quand l'abonnement dit que l'accès est arrêté : le paywall remplace alors l'accueil.
  bool _noAccess = false;

  /// Monte à chaque relecture de l'abonnement : le paywall se relit avec elle.
  int _accessChecks = 0;

  /// Monte quand une proposition vient d'être acceptée : les prochaines visites se relisent.
  int _visitsReads = 0;

  /// Monte quand l'écran d'abonnement rouvre l'accueil : une lecture de l'accueil lancée avant
  /// (retour dans l'app) répondrait « arrêté » trop tard, et ne doit pas refermer l'accueil.
  int _reopened = 0;
  String? _accessError;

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
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final res = await widget.getLinkedCareRecipient();
    final careRecipient = res.when(ok: (c) => c, err: (_) => null);
    final reopened = _reopened;
    final stopped = careRecipient == null
        ? null
        : await _accessStopped(careRecipient.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _accessError = null;
      if (stopped != null && reopened == _reopened) _noAccess = stopped;
      res.when(
        ok: (careRecipient) => _careRecipient = careRecipient,
        err: (error) => _loadError = elderErrorMessage(
          error,
          fallback: "Votre accueil n'a pas pu se charger. Réessayez.",
        ),
      );
    });
  }

  /// Vrai si l'essai est fini et qu'aucun abonnement ne donne l'accès actif. Null quand la
  /// lecture échoue : l'accueil ne se coupe pas sur un souci de réseau, ses écrans disent leurs
  /// propres erreurs, et la base refuse de toute façon les données sans accès actif (RLS).
  Future<bool?> _accessStopped(String careRecipientId) async {
    final res = await widget.subscription.getSubscription(
      careRecipientId: careRecipientId,
    );
    return res.when(
      ok: (subscription) =>
          subscription.stateAt(DateTime.now()) is SubscriptionExpired,
      err: (_) => null,
    );
  }

  /// Relit l'abonnement sans recharger l'accueil. [asked] : la personne vient d'appuyer sur
  /// « Vérifier à nouveau », une lecture qui échoue doit alors se voir.
  Future<void> _refreshAccess({bool asked = false}) async {
    final id = _careRecipient?.id;
    if (id == null) return;
    final reopened = _reopened;
    final stopped = await _accessStopped(id);
    if (!mounted || reopened != _reopened) return;
    setState(() {
      // Le paywall n'est recréé (donc relu) que si l'abonnement vient de se lire : sans réseau,
      // il échouerait à son tour et remplacerait le message principal par son erreur. Au retour
      // dans l'app (asked faux), il se relit déjà seul, par son propre observateur.
      if (asked && stopped != null) _accessChecks++;
      if (stopped != null) _noAccess = stopped;
      _accessError = stopped == null && asked ? _accessCheckFailed : null;
    });
  }

  /// L'écran d'abonnement vient de lire l'abonnement (au chargement, à « Réessayer ») : si l'accès
  /// est actif, l'accueil revient sans que la personne ait à appuyer sur « Vérifier à nouveau ».
  void _openIfActive(SubscriptionState state) {
    if (!_noAccess || state is SubscriptionExpired) return;
    _reopened++;
    setState(() {
      _noAccess = false;
      _accessError = null;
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
    // Pendant que l'app dormait, la famille a pu payer, ou l'accès s'arrêter.
    unawaited(_refreshAccess());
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

  /// L'annulation de la carte des visites, qui relit aussi « Aujourd'hui » : une visite annulée
  /// ne doit pas rester dans la journée. Absente si l'app ne permet pas d'annuler.
  CancelVisit? get _cancelVisit {
    final cancel = widget.cancelVisit;
    if (cancel == null) return null;
    return ({required String registrationId}) async {
      final res = await cancel(registrationId: registrationId);
      if (mounted && res.isOk) setState(() => _visitsCancelled++);
      return res;
    };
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

    if (!_loading &&
        _loadError == null &&
        _careRecipient != null &&
        _noAccess) {
      return _paywall(theme, controller);
    }

    if (!_loading && _loadError == null && _careRecipient != null) {
      // Au-delà de 160 % de taille de texte, la date, l'appel et les deux
      // boutons de réponse ne tiennent plus ensemble : l'accueil défile plutôt
      // que de couper. Au plancher de 130 %, rien ne défile.
      final bounded = MediaQuery.textScalerOf(context).scale(1) <= 1.6;
      final stack = _stack(theme);
      final bottom = _bottom(theme, controller);
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              // Le SOS reste en bas, toujours visible (AIN-03) ; la proposition,
              // le récap et les nouvelles s'empilent au-dessus et défilent si
              // l'écran est trop petit. Au-delà de 160 % de taille de texte,
              // tout défile ensemble plutôt que de couper.
              child: bounded
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            // La barre reste visible : un haut qui défile sans
                            // rien le montrer coupe un bouton sans prévenir.
                            child: Scrollbar(
                              controller: _scrollController,
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                controller: _scrollController,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: stack,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          ...bottom,
                        ],
                      ),
                    )
                  : Scrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ...stack,
                            const SizedBox(height: 16),
                            ...bottom,
                          ],
                        ),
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

  /// L'accès est arrêté : l'écran de l'abonnement, en variante Aîné, remplace l'accueil.
  /// La personne aidée ne paie jamais, donc aucun prix ni bouton d'achat : l'écran lui dit de
  /// demander à son proche. Le SOS et la déconnexion restent en bas, comme sur l'accueil.
  Widget _paywall(ThemeData theme, AuthController controller) {
    // Même seuil que l'accueil : au-delà de 160 % de taille de texte, tout défile ensemble.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final bounded = scale <= 1.6;
    final page = KeyedSubtree(
      // Une nouvelle clé à chaque vérification : l'écran relit alors l'abonnement.
      key: ValueKey(_accessChecks),
      child: widget.subscription.paywallPage(
        careRecipientId: _careRecipient!.id,
        audience: PaywallAudience.elder,
        careRecipientName: _careRecipient!.fullName.trim(),
        onSubscriptionRead: _openIfActive,
      ),
    );
    final scrolling = [
      // La hauteur suit la taille du texte : un texte agrandi tient dans le même nombre de lignes.
      SizedBox(height: 420 * (scale < 1 ? 1 : scale), child: page),
      const SizedBox(height: 16),
      if (_accessError case final error?)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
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
      FilledButton.icon(
        onPressed: () => _refreshAccess(asked: true),
        icon: const Icon(Icons.refresh, size: 32),
        label: const Text('Vérifier à nouveau'),
      ),
      const SizedBox(height: 16),
      ..._signOut(theme, controller),
    ];
    final sos = _sosBlock(theme);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: bounded
                // Seul le SOS reste fixe en bas : le message, la vérification et la
                // déconnexion défilent ensemble, pour que le message se lise en entier.
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: scrolling,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...sos,
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...scrolling,
                        const SizedBox(height: 16),
                        ...sos,
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// Ce qui s'empile au-dessus du SOS quand la fiche est liée : la date du jour,
  /// la proposition d'activité, le récap vocal, l'accès aux nouvelles puis les
  /// prochaines visites.
  List<Widget> _stack(ThemeData theme) {
    return [
      // Comme la maquette « Ma journée » : la date du jour ouvre l'accueil, sans salutation.
      const TodayDateHeader(),
      const SizedBox(height: 16),
      // Avec une proposition, le panneau garde une hauteur fixe : Oui et Non
      // gardent leur taille. Sans proposition, il prend la hauteur de sa phrase.
      ProposalPanel(
        careRecipientId: _careRecipient!.id,
        loadProposal: widget.loadProposal,
        answerProposal: widget.answerProposal,
        onAnswered: (answered) {
          if (answered.status == RegistrationStatus.acceptee) {
            setState(() => _visitsReads++);
          }
        },
      ),
      const SizedBox(height: 16),
      // Les moments du jour avant le bouton Écouter, comme la maquette « Ma journée ».
      if (widget.listTodayAgenda case final agenda?)
        TodayMoments(
          // Une nouvelle clé relit la liste : la visite acceptée y apparaît tout de suite.
          key: ValueKey(('moments', _visitsReads, _visitsCancelled)),
          careRecipientId: _careRecipient!.id,
          listTodayAgenda: agenda,
        ),
      RecapPlayer(
        careRecipientId: _careRecipient!.id,
        getDailyRecap: widget.getDailyRecap,
        speech: widget.speech,
        listTodayAgenda: widget.listTodayAgenda,
      ),
      const SizedBox(height: 16),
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
      // L'espace au-dessus vient de la carte : sans visite, elle ne prend aucune place.
      UpcomingVisitsCard(
        // Une nouvelle clé relit la carte : la visite acceptée y apparaît tout de suite.
        key: ValueKey(_visitsReads),
        careRecipientId: _careRecipient!.id,
        listUpcomingVisits: widget.listUpcomingVisits,
        cancelVisit: _cancelVisit,
      ),
      LatestMonthlyRecapCard(
        careRecipientId: _careRecipient!.id,
        listMonthlyRecaps: widget.listMonthlyRecaps,
        getRecapDownloadUrl: widget.getRecapDownloadUrl,
        openUrl: widget.openPdf,
      ),
      if (widget.extractDocumentText != null &&
          widget.pickDocument != null) ...[
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DocumentReaderPage(
                  extractText: widget.extractDocumentText!,
                  pickImage: widget.pickDocument!,
                  speech: widget.speech,
                ),
              ),
            );
          },
          icon: const Icon(Icons.document_scanner, size: 32),
          label: const Text('Lire un document'),
        ),
      ],
    ];
  }

  /// Le bas fixe de l'accueil : l'appel de l'aidant et la déconnexion.
  List<Widget> _bottom(ThemeData theme, AuthController controller) => [
    ..._sosBlock(theme),
    const SizedBox(height: 16),
    ..._signOut(theme, controller),
  ];

  /// L'appel de l'aidant, avec de quoi relire son numéro s'il ne se charge pas.
  /// L'appel reste joignable même si la proposition ne se charge pas ;
  /// seul le numéro est relu ici.
  List<Widget> _sosBlock(ThemeData theme) => [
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
  ];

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
          'Vous appelez ${_sosContact!.name}',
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
    if (controller.error != null)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Semantics(
          liveRegion: true,
          child: Text(
            // Le message d'auth est écrit pour les aidants (tutoiement).
            "La déconnexion n'a pas abouti. Réessayez.",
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
