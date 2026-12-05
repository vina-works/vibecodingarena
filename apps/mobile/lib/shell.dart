import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_tasks/vca_tasks.dart';

/// Les features branchées dans l'app Famille. Chaque feature est tenue par son package.
class FamilyFeatures {
  const FamilyFeatures({required this.circle, required this.tasks, required this.activities});

  final CircleFeature circle;
  final TasksFeature tasks;
  final ActivitiesFeature activities;
}

/// Écran principal une fois connecté : trois onglets, Cercle, Planning et Activités.
///
/// Il reçoit des fonctions qui construisent les pages, pour se tester sans client Supabase.
class FamilyShell extends StatefulWidget {
  const FamilyShell({
    super.key,
    required this.circlePage,
    required this.tasksPage,
    required this.activitiesPage,
    required this.onSignOut,
  });

  FamilyShell.fromFeatures(FamilyFeatures features, {Key? key, required VoidCallback? onSignOut})
      : this(
          key: key,
          circlePage: (onSelected) => features.circle.page(onCareRecipientSelected: onSelected),
          tasksPage: (id) => features.tasks.page(careRecipientId: id),
          activitiesPage: (id) => features.activities.page(careRecipientId: id),
          onSignOut: onSignOut,
        );

  final Widget Function(ValueChanged<String?> onCareRecipientSelected) circlePage;
  final Widget Function(String careRecipientId) tasksPage;
  final Widget Function(String careRecipientId) activitiesPage;

  /// Null pendant une opération en cours : le bouton est alors désactivé.
  final VoidCallback? onSignOut;

  @override
  State<FamilyShell> createState() => _FamilyShellState();
}

class _FamilyShellState extends State<FamilyShell> {
  int _tab = 0;

  /// La personne aidée choisie dans l'onglet Cercle. Planning et Activités en dépendent.
  String? _careRecipientId;

  @override
  Widget build(BuildContext context) {
    final id = _careRecipientId;
    final pages = [
      widget.circlePage((id) => setState(() => _careRecipientId = id)),
      id == null ? const _NoCareRecipient() : widget.tasksPage(id),
      id == null ? const _NoCareRecipient() : widget.activitiesPage(id),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vibe Coding Arena'),
        actions: [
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
