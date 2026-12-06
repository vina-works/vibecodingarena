import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_tasks/vca_tasks.dart';

/// Les features branchées dans l'app Famille. Chaque feature est tenue par son package.
class FamilyFeatures {
  const FamilyFeatures({
    required this.circle,
    required this.tasks,
    required this.activities,
    required this.journal,
    required this.dictation,
  });

  final CircleFeature circle;
  final TasksFeature tasks;
  final ActivitiesFeature activities;
  final JournalFeature journal;
  final DictationFeature dictation;
}

/// Écran principal une fois connecté : Accueil (la semaine), Planning, Cercle au centre sur le dôme,
/// Activités, qui garde le Journal en second onglet (À venir, puis Journal : la même activité, avant
/// et après), et Équité.
///
/// Il reçoit des fonctions qui construisent les pages, pour se tester sans client Supabase.
class FamilyShell extends StatefulWidget {
  const FamilyShell({
    super.key,
    required this.circlePage,
    required this.tasksPage,
    required this.activitiesPage,
    required this.journalPage,
    required this.weekPage,
    required this.equityPage,
    required this.dictationPage,
    this.documentPage,
    required this.onSignOut,
  });

  FamilyShell.fromFeatures(FamilyFeatures features, {Key? key, required VoidCallback? onSignOut})
      : this(
          key: key,
          circlePage: (onSelected) => features.circle.page(onCareRecipientSelected: onSelected),
          tasksPage: (id) => features.tasks.page(careRecipientId: id),
          activitiesPage: (id) => features.activities.page(careRecipientId: id),
          journalPage: (id) => features.journal.page(careRecipientId: id),
          weekPage: (id) => features.tasks.weekPage(careRecipientId: id),
          equityPage: (id) => features.tasks.equityPage(careRecipientId: id),
          dictationPage: (id) => features.dictation.page(careRecipientId: id),
          documentPage: features.dictation.canScanDocument
              ? (id) => features.dictation.documentPage(careRecipientId: id)!
              : null,
          onSignOut: onSignOut,
        );

  final Widget Function(ValueChanged<String?> onCareRecipientSelected) circlePage;
  final Widget Function(String careRecipientId) tasksPage;
  final Widget Function(String careRecipientId) activitiesPage;
  final Widget Function(String careRecipientId) journalPage;
  final Widget Function(String careRecipientId) weekPage;
  final Widget Function(String careRecipientId) equityPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Dicter ».
  final Widget Function(String careRecipientId) dictationPage;

  /// Écran plein, ouvert depuis Planning par le bouton « Lire un document ». Null quand la lecture OCR n'est pas configurée.
  final Widget Function(String careRecipientId)? documentPage;

  /// Null pendant une opération en cours : le bouton est alors désactivé.
  final VoidCallback? onSignOut;

  @override
  State<FamilyShell> createState() => _FamilyShellState();
}

class _FamilyShellState extends State<FamilyShell> {
  static const _planningTab = 1;
  static const _cercleTab = 2;

  // On arrive sur Cercle : Planning et Activités attendent qu'un proche y soit choisi.
  int _tab = _cercleTab;

  /// La personne aidée choisie dans l'onglet Cercle. Tous les autres onglets en dépendent.
  String? _careRecipientId;

  /// Change au retour de la dictée : le planning se recharge et montre les
  /// tâches que l'aidant vient d'enregistrer.
  int _planningVersion = 0;

  Future<void> _openDictation(String id) =>
      _openFullScreen((id) => widget.dictationPage(id), id);

  Future<void> _openDocument(String id) => _openFullScreen(widget.documentPage, id);

  Future<void> _openFullScreen(Widget Function(String id)? page, String id) async {
    if (page == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page(id)));
    if (mounted) setState(() => _planningVersion++);
  }

  @override
  Widget build(BuildContext context) {
    final id = _careRecipientId;
    final pages = [
      id == null ? const _NoCareRecipient() : widget.weekPage(id),
      id == null
          ? const _NoCareRecipient()
          : KeyedSubtree(key: ValueKey(_planningVersion), child: widget.tasksPage(id)),
      widget.circlePage((id) => setState(() => _careRecipientId = id)),
      _ActivitiesTabs(
        upcoming: id == null ? const _NoCareRecipient() : widget.activitiesPage(id),
        journal: id == null ? const _NoCareRecipient() : widget.journalPage(id),
      ),
      id == null ? const _NoCareRecipient() : widget.equityPage(id),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vibe Coding Arena'),
        actions: [
          if (_tab == _planningTab && id != null && widget.documentPage != null)
            IconButton(
              tooltip: 'Lire un document',
              onPressed: () => _openDocument(id),
              icon: const Icon(Icons.document_scanner_outlined),
            ),
          if (_tab == _planningTab && id != null)
            IconButton(
              tooltip: 'Dicter',
              onPressed: () => _openDictation(id),
              icon: const Icon(Icons.mic),
            ),
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: SimoneBarre(
        selectedIndex: _tab,
        centre: _cercleTab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          SimoneDestination(icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Accueil'),
          SimoneDestination(
            icon: Icons.calendar_month_outlined,
            selectedIcon: Icons.calendar_month,
            label: 'Planning',
          ),
          SimoneDestination(icon: Icons.people_outline, label: 'Cercle'),
          SimoneDestination(
            icon: Icons.local_activity_outlined,
            selectedIcon: Icons.local_activity,
            label: 'Activités',
          ),
          SimoneDestination(icon: Icons.balance_outlined, selectedIcon: Icons.balance, label: 'Équité'),
        ],
      ),
    );
  }
}

/// Activités en deux onglets : ce qui est à venir, puis le Journal de ce qui a eu lieu.
class _ActivitiesTabs extends StatelessWidget {
  const _ActivitiesTabs({required this.upcoming, required this.journal});

  final Widget upcoming;
  final Widget journal;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'À venir'),
              Tab(text: 'Journal'),
            ],
          ),
          Expanded(child: TabBarView(children: [upcoming, journal])),
        ],
      ),
    );
  }
}

class _NoCareRecipient extends StatelessWidget {
  const _NoCareRecipient();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Crée ou choisis d\'abord un proche dans l\'onglet Cercle.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
