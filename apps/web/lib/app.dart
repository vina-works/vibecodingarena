import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_recap/vca_recap.dart';

import 'package:vca_dsm/vca_dsm.dart';

class WebApp extends StatefulWidget {
  const WebApp({
    super.key,
    required this.auth,
    required this.organizations,
    required this.activities,
    required this.notifications,
    required this.journal,
    this.recap,
    this.ocr,
    this.dictation,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;
  final EhpadJournalController journal;
  final RecapController? recap;
  final OcrController? ocr;
  final TextDictationController? dictation;

  @override
  State<WebApp> createState() => _WebAppState();
}

class _WebAppState extends State<WebApp> {
  SimoneThemeMode _themeMode = SimoneThemeMode.clair;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simone - Espace partenaire',
      theme: buildSimoneTheme(
        mode: _themeMode,
        taille: SimoneTaille.partenaire,
      ),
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
            journal: widget.journal,
            recap: widget.recap,
            ocr: widget.ocr,
            dictation: widget.dictation,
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
    required this.journal,
    this.recap,
    this.ocr,
    this.dictation,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;
  final EhpadJournalController journal;
  final RecapController? recap;
  final OcrController? ocr;
  final TextDictationController? dictation;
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

  void _selectTab(int nextIndex, bool showJournal, bool showRecaps) {
    setState(() => _index = nextIndex);
    final org = widget.organizations.organization;
    if (nextIndex == 0) {
      if (org != null) {
        widget.activities.loadOrganizationActivities(org.id);
      }
      return;
    }
    var offset = 1;
    if (showJournal) {
      if (nextIndex == offset) {
        if (org != null) {
          widget.journal.loadResidents(org.id);
        }
        return;
      }
      offset++;
    }
    if (showRecaps) {
      if (nextIndex == offset) {
        if (org != null) {
          widget.recap?.loadResidents(org.id);
        }
        return;
      }
      offset++;
    }
    widget.notifications.load();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.auth.profile!;
    final displayName = profile.displayName ?? profile.email;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.notifications, widget.organizations]),
      builder: (context, _) {
        final org = widget.organizations.organization;
        final showJournal = org != null && org.type == OrganizationType.ehpad;
        final showRecaps = showJournal && widget.recap != null;

        final pages = <Widget>[
          OrganizerSpacePage(
            organizationController: widget.organizations,
            activitiesController: widget.activities,
            ocrController: widget.ocr,
          ),
          if (showJournal)
            EhpadJournalPage(
              ehpadId: org.id,
              ehpadName: org.name,
              controller: widget.journal,
              dictation: widget.dictation,
            ),
          if (showRecaps)
            EhpadRecapsPage(
              ehpadId: org.id,
              ehpadName: org.name,
              controller: widget.recap!,
            ),
          NotificationsPage(controller: widget.notifications),
        ];
        final activeIndex = _index.clamp(0, pages.length - 1);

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
                          selectedIndex: activeIndex,
                          extended: constraints.maxWidth >= 1100,
                          onDestinationSelected: (i) =>
                              _selectTab(i, showJournal, showRecaps),
                          destinations: [
                            const NavigationRailDestination(
                              icon: Icon(Icons.apartment_outlined),
                              label: Text('Espace partenaire'),
                            ),
                            if (showJournal)
                              const NavigationRailDestination(
                                icon: Icon(Icons.menu_book_outlined),
                                label: Text('Journal EHPAD'),
                              ),
                            if (showRecaps)
                              const NavigationRailDestination(
                                icon: Icon(Icons.auto_stories_outlined),
                                label: Text('Carnets du mois'),
                              ),
                            NavigationRailDestination(
                              icon: notifIcon,
                              label: const Text('Notifications'),
                            ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: pages[activeIndex]),
                      ],
                    )
                  : pages[activeIndex],
              bottomNavigationBar: isDesktop
                  ? null
                  : NavigationBar(
                      selectedIndex: activeIndex,
                      onDestinationSelected: (i) =>
                          _selectTab(i, showJournal, showRecaps),
                      destinations: [
                        const NavigationDestination(
                          icon: Icon(Icons.apartment_outlined),
                          label: 'Structure',
                        ),
                        if (showJournal)
                          const NavigationDestination(
                            icon: Icon(Icons.menu_book_outlined),
                            label: 'Journal',
                          ),
                        if (showRecaps)
                          const NavigationDestination(
                            icon: Icon(Icons.auto_stories_outlined),
                            label: 'Carnets',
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
