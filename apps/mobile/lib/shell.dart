import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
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

/// Écran principal une fois connecté : quatre onglets, Cercle, Planning, Activités et Journal.
///
/// Il reçoit des fonctions qui construisent les pages, pour se tester sans client Supabase.
class FamilyShell extends StatefulWidget {
  const FamilyShell({
    super.key,
    required this.circlePage,
    required this.tasksPage,
    required this.activitiesPage,
    required this.journalPage,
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

  int _tab = 0;

  /// La personne aidée choisie dans l'onglet Cercle. Planning, Activités et Journal en dépendent.
  String? _careRecipientId;

  /// Change au retour de la dictée : le planning se recharge et montre les
  /// tâches que l'aidant vient d'enregistrer.
  int _planningVersion = 0;

  Future<void> _openDictation(String id) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => widget.dictationPage(id)));
    if (mounted) setState(() => _planningVersion++);
  }

  Future<void> _openDocument(String id) async {
    final page = widget.documentPage;
    if (page == null) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page(id)));
    if (mounted) setState(() => _planningVersion++);
  }

  @override
  Widget build(BuildContext context) {
    final id = _careRecipientId;
    final pages = [
      widget.circlePage((id) => setState(() => _careRecipientId = id)),
      id == null
          ? const _NoCareRecipient()
          : KeyedSubtree(key: ValueKey(_planningVersion), child: widget.tasksPage(id)),
      id == null ? const _NoCareRecipient() : widget.activitiesPage(id),
      id == null ? const _NoCareRecipient() : widget.journalPage(id),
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Cercle'),
          NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Planning'),
          NavigationDestination(icon: Icon(Icons.local_activity_outlined), label: 'Activités'),
          NavigationDestination(icon: Icon(Icons.article_outlined), label: 'Journal'),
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
