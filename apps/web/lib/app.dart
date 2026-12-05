import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_organizations/vca_organizations.dart';

class WebApp extends StatelessWidget {
  const WebApp({
    super.key,
    required this.auth,
    required this.organizations,
    required this.activities,
    required this.notifications,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vibe Coding Arena',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          if (!auth.ready || auth.recovering || auth.profile == null) {
            return AuthGate(controller: auth);
          }
          return WebHomeShell(
            auth: auth,
            organizations: organizations,
            activities: activities,
            notifications: notifications,
          );
        },
      ),
    );
  }
}

class WebHomeShell extends StatefulWidget {
  const WebHomeShell({
    super.key,
    required this.auth,
    required this.organizations,
    required this.activities,
    required this.notifications,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;

  @override
  State<WebHomeShell> createState() => _WebHomeShellState();
}

class _WebHomeShellState extends State<WebHomeShell> {
  int _index = 0;
  String? _loadedForProfileId;

  @override
  void initState() {
    super.initState();
    _loadInitialDataIfNeeded();
  }

  @override
  void didUpdateWidget(covariant WebHomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadInitialDataIfNeeded();
  }

  void _loadInitialDataIfNeeded() {
    final profile = widget.auth.profile;
    if (profile != null && profile.id != _loadedForProfileId) {
      _loadedForProfileId = profile.id;
      _refreshAll();
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      widget.organizations.load(),
      widget.activities.loadCatalog(),
      widget.activities.loadFamilyData(),
      widget.notifications.load(),
    ]);
  }

  void _selectTab(int nextIndex) {
    setState(() => _index = nextIndex);
    switch (nextIndex) {
      case 0:
        widget.activities.loadCatalog();
      case 1:
        widget.activities.loadFamilyData();
      case 3:
        widget.notifications.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.auth.profile!;
    final displayName = profile.displayName ?? profile.email;

    final pages = [
      ActivitiesCatalogPage(controller: widget.activities),
      FamilyRegistrationsPage(controller: widget.activities),
      OrganizerSpacePage(
        organizationController: widget.organizations,
        activitiesController: widget.activities,
      ),
      NotificationsPage(controller: widget.notifications),
    ];

    return ListenableBuilder(
      listenable: widget.notifications,
      builder: (context, _) {
        final badgeCount = widget.notifications.badgeCount;
        final notifIcon = badgeCount > 0
            ? Badge(
                label: Text('$badgeCount'),
                child: const Icon(Icons.notifications_outlined),
              )
            : const Icon(Icons.notifications_outlined);

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 800;
            final showGreeting = constraints.maxWidth >= 560;

            return Scaffold(
              appBar: AppBar(
                title: const Text('Vibe Coding Arena'),
                actions: [
                  if (showGreeting)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('Bienvenue $displayName'),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Actualiser les données',
                    onPressed: _refreshAll,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: 'Se déconnecter',
                    onPressed: widget.auth.busy ? null : widget.auth.signOut,
                    icon: const Icon(Icons.logout),
                  ),
                ],
              ),
              body: isDesktop
                  ? Row(
                      children: [
                        NavigationRail(
                          selectedIndex: _index,
                          extended: constraints.maxWidth >= 1100,
                          onDestinationSelected: _selectTab,
                          destinations: [
                            const NavigationRailDestination(
                              icon: Icon(Icons.event_available_outlined),
                              label: Text('Activités'),
                            ),
                            const NavigationRailDestination(
                              icon: Icon(Icons.favorite_outline),
                              label: Text('Suivi proche'),
                            ),
                            const NavigationRailDestination(
                              icon: Icon(Icons.apartment_outlined),
                              label: Text('Espace structure'),
                            ),
                            NavigationRailDestination(
                              icon: notifIcon,
                              label: const Text('Notifications'),
                            ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: pages[_index]),
                      ],
                    )
                  : pages[_index],
              bottomNavigationBar: isDesktop
                  ? null
                  : NavigationBar(
                      selectedIndex: _index,
                      onDestinationSelected: _selectTab,
                      destinations: [
                        const NavigationDestination(
                          icon: Icon(Icons.event_available_outlined),
                          label: 'Activités',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.favorite_outline),
                          label: 'Suivi proche',
                        ),
                        const NavigationDestination(
                          icon: Icon(Icons.apartment_outlined),
                          label: 'Structure',
                        ),
                        NavigationDestination(
                          icon: notifIcon,
                          label: 'Alertes',
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}
