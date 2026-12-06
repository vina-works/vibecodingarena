import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_recap/vca_recap.dart';

import 'package:vca_dsm/vca_dsm.dart';

import 'app_logo.dart';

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
    this.myPhone,
  });

  final AuthController auth;
  final OrganizationController organizations;
  final ActivitiesController activities;
  final NotificationsController notifications;
  final EhpadJournalController journal;
  final RecapController? recap;
  final OcrController? ocr;
  final TextDictationController? dictation;
  final MyPhoneUseCases? myPhone;

  @override
  State<WebApp> createState() => _WebAppState();
}

class _WebAppState extends State<WebApp> {
  SimoneThemeMode _themeMode = SimoneThemeMode.clair;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Simone - Espace partenaire',
      // Sans ces délégués, les sélecteurs de date et d'heure s'affichent en
      // anglais et au format 12 h (AM/PM).
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Le cadran suit la langue, mais la saisie au clavier de l'heure ne
      // regarde que ce réglage : sans lui, « 15 » est refusé.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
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
            return AuthGate(
              controller: widget.auth,
              brand: const AuthBrand(
                name: 'Simone - Espace partenaire',
                logo: AppLogo(),
              ),
            );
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
            myPhone: widget.myPhone,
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
    this.myPhone,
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
  final MyPhoneUseCases? myPhone;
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
      listenable: Listenable.merge([
        widget.notifications,
        widget.organizations,
      ]),
      builder: (context, _) {
        final org = widget.organizations.organization;
        final showJournal = org != null && org.type == OrganizationType.ehpad;
        final showRecaps = showJournal && widget.recap != null;

        final pages = <Widget>[
          OrganizerSpacePage(
            organizationController: widget.organizations,
            activitiesController: widget.activities,
            ocrController: widget.ocr,
            dictationController: widget.dictation,
          ),
          if (showJournal)
            EhpadJournalPage(
              ehpadId: org.id,
              ehpadName: org.name,
              controller: widget.journal,
              dictation: widget.dictation,
              ocrController: widget.ocr,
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
                titleSpacing: 16,
                toolbarHeight: 64,
                title: _HeaderTitle(compact: !showGreeting),
                actions: [
                  if (showGreeting)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('Bienvenue $displayName'),
                      ),
                    ),
                  if (widget.myPhone != null)
                    Tooltip(
                      message: 'Mon profil',
                      child: TextButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              PartnerProfileDialog(myPhone: widget.myPhone!),
                        ),
                        icon: const Icon(Icons.person_outline),
                        label: const Text('Mon profil'),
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
                      // Sans stretch, une page courte se centre en hauteur.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        VerticalDivider(
                          width: 3,
                          thickness: 3,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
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

/// Titre de l'en-tête : le logo, le nom de l'app et l'espace où l'on se trouve.
class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({required this.compact});

  /// Sur un écran étroit, le nom de l'espace laisse la place aux actions.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: 'Simone - Espace partenaire',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 36),
            const SizedBox(width: 12),
            Text('Simone', style: theme.appBarTheme.titleTextStyle),
            if (!compact) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Espace partenaire',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dialogue permettant à un membre du personnel de consulter, modifier ou effacer
/// son numéro de téléphone sur son profil.
class PartnerProfileDialog extends StatefulWidget {
  const PartnerProfileDialog({super.key, required this.myPhone});

  final MyPhoneUseCases myPhone;

  @override
  State<PartnerProfileDialog> createState() => _PartnerProfileDialogState();
}

class _PartnerProfileDialogState extends State<PartnerProfileDialog> {
  final _phoneController = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  String? _currentPhone;
  String? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await widget.myPhone.getMyPhone();
    if (!mounted) return;
    setState(() {
      _loading = false;
      res.when(
        ok: (phone) {
          _currentPhone = phone;
          _phoneController.text = phone ?? '';
        },
        err: (e) {
          _error = e.message;
        },
      );
    });
  }

  Future<void> _save() async {
    final text = _phoneController.text;
    setState(() {
      _busy = true;
      _info = null;
      _error = null;
    });
    final res = await widget.myPhone.updateMyPhone(text);
    if (!mounted) return;
    String? errorMsg;
    res.when(ok: (_) {}, err: (e) => errorMsg = e.message);
    if (errorMsg != null) {
      setState(() {
        _busy = false;
        _error = errorMsg;
      });
      return;
    }
    final reloaded = await widget.myPhone.getMyPhone();
    if (!mounted) return;
    String? reloadedPhone;
    reloaded.when(ok: (p) => reloadedPhone = p, err: (_) {});
    setState(() {
      _busy = false;
      _currentPhone =
          reloadedPhone ?? (text.trim().isEmpty ? null : text.trim());
      _phoneController.text = _currentPhone ?? '';
      _info = text.trim().isEmpty
          ? 'Ton numéro est effacé.'
          : 'Ton numéro est enregistré.';
    });
  }

  Future<void> _clear() async {
    setState(() {
      _busy = true;
      _info = null;
      _error = null;
    });
    final res = await widget.myPhone.updateMyPhone('');
    if (!mounted) return;
    String? errorMsg;
    res.when(ok: (_) {}, err: (e) => errorMsg = e.message);
    if (errorMsg != null) {
      setState(() {
        _busy = false;
        _error = errorMsg;
      });
      return;
    }
    final reloaded = await widget.myPhone.getMyPhone();
    if (!mounted) return;
    String? reloadedPhone;
    reloaded.when(ok: (p) => reloadedPhone = p, err: (_) {});
    setState(() {
      _busy = false;
      _currentPhone = reloadedPhone;
      _phoneController.clear();
      _info = 'Ton numéro est effacé.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Mon profil'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else ...[
              if (_currentPhone != null && _currentPhone!.isNotEmpty)
                Text(
                  'Numéro actuel : $_currentPhone',
                  style: theme.textTheme.bodyMedium,
                )
              else
                Text(
                  'Aucun numéro enregistré.',
                  style: theme.textTheme.bodyMedium,
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _phoneController,
                enabled: !_busy,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : _save(),
                decoration: const InputDecoration(
                  labelText: 'Numéro de téléphone',
                  hintText: '06 12 34 56 78',
                ),
              ),
              if (_info != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _info!,
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
        TextButton(
          onPressed: _loading || _busy ? null : _clear,
          child: const Text('Effacer'),
        ),
        FilledButton(
          onPressed: _loading || _busy ? null : _save,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
