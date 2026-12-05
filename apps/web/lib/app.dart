import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_organizations/vca_organizations.dart';

import 'theme.dart';

class WebApp extends StatefulWidget {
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
  State<WebApp> createState() => _WebAppState();
}

class _WebAppState extends State<WebApp> {
  SimoneThemeMode _themeMode = SimoneThemeMode.clair;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simone - Espace partenaire',
      theme: buildSimoneWebTheme(_themeMode),
      home: ListenableBuilder(
        listenable: widget.auth,
        builder: (context, _) {
          if (!widget.auth.ready ||
              widget.auth.recovering ||
              widget.auth.profile == null) {
            return AuthGate(controller: widget.auth);
          }
          return WebHomeShell(
            auth: widget.auth,
            organizations: widget.organizations,
            activities: widget.activities,
            notifications: widget.notifications,
            themeMode: _themeMode,
            onThemeModeChanged: (next) => setState(() => _themeMode = next),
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
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;
  final SimoneThemeMode themeMode;
  final ValueChanged<SimoneThemeMode> onThemeModeChanged;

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
    await widget.organizations.load();
    final org = widget.organizations.organization;
    await Future.wait([
      if (org != null) widget.activities.loadOrganizationActivities(org.id),
      widget.notifications.load(),
    ]);
  }

  void _selectTab(int nextIndex) {
    setState(() => _index = nextIndex);
    switch (nextIndex) {
      case 0:
        final org = widget.organizations.organization;
        if (org != null) {
          widget.activities.loadOrganizationActivities(org.id);
        }
      case 1:
        widget.notifications.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.auth.profile!;
    final displayName = profile.displayName ?? profile.email;

    final pages = [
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
                title: const Text('Simone - Espace partenaire'),
                actions: [
                  if (showGreeting)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('Bienvenue $displayName'),
                      ),
                    ),
                  PopupMenuButton<SimoneThemeMode>(
                    tooltip: 'Changer le thème',
                    icon: Icon(widget.themeMode.icon),
                    initialValue: widget.themeMode,
                    onSelected: widget.onThemeModeChanged,
                    itemBuilder: (context) => [
                      for (final mode in SimoneThemeMode.values)
                        PopupMenuItem<SimoneThemeMode>(
                          value: mode,
                          child: Row(
                            children: [
                              Icon(
                                mode.icon,
                                size: 20,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              const SizedBox(width: 8),
                              Text(mode.label),
                            ],
                          ),
                        ),
                    ],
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
                              icon: Icon(Icons.apartment_outlined),
                              label: Text('Espace partenaire'),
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
                          icon: Icon(Icons.apartment_outlined),
                          label: 'Structure',
                        ),
                        NavigationDestination(
                          icon: notifIcon,
                          label: 'Notifications',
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
