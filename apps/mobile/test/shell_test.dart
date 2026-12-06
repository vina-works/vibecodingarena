import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_tasks/vca_tasks.dart';
import 'package:vca_mobile/shell.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';

/// Compte ses montages : un nouveau montage, c'est un planning rechargé.
class _CountingPlanning extends StatefulWidget {
  const _CountingPlanning(this.mounts);
  final List<int> mounts;

  @override
  State<_CountingPlanning> createState() => _CountingPlanningState();
}

class _CountingPlanningState extends State<_CountingPlanning> {
  @override
  void initState() {
    super.initState();
    widget.mounts.add(widget.mounts.length + 1);
  }

  @override
  Widget build(BuildContext context) => const Text('planning');
}

/// Un abonnement actif : ces tests regardent le cadre, pas le paywall (voir shell_subscription_test.dart).
final _activeGate = SubscriptionGate(
  getSubscription: ({required careRecipientId}) async =>
      Result.ok(Subscription(careRecipientId: careRecipientId, status: 'active')),
  isPrincipal: (_) async => const Result.ok(true),
  paywallPage: (id, audience, _) => Text('paywall de $id'),
);

Widget _shell() => MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => Text('planning de $id'),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    );

/// Un 6 décembre 2026 : l'en-tête de Planning et d'Équité porte le mois.
final _gateDecembre = SubscriptionGate(
  getSubscription: _activeGate.getSubscription,
  isPrincipal: _activeGate.isPrincipal,
  paywallPage: _activeGate.paywallPage,
  now: () => DateTime(2026, 12, 6),
);

SimoneEnTete _enTete(WidgetTester tester) => tester.widget<SimoneEnTete>(find.byType(SimoneEnTete));

void main() {
  testWidgets('chaque onglet a son en-tête Simone, plus de bandeau « Simone Famille »', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSimoneTheme(),
        home: FamilyShell(
          circlePage: (onSelected) => TextButton(
            onPressed: () => onSelected('proche-1'),
            child: const Text('Choisir Mamie'),
          ),
          tasksPage: (id) => Text('planning de $id'),
          activitiesPage: (id) => Text('activités de $id'),
          journalPage: (id) => Text('journal de $id'),
          weekPage: (id) => Text('semaine de $id'),
          equityPage: (id) => Text('équité de $id'),
          dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
          subscriptionGate: _gateDecembre,
          onSignOut: () {},
        ),
      ),
    );
    expect(find.text('Simone Famille'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(_enTete(tester).titre, 'Le cercle');

    final attendus = {
      'Accueil': ('Les 7 jours', 'Pour tout le cercle', true),
      'Planning': ('Décembre 2026', 'Le planning', false),
      'Activités': ('Sorties et ateliers', 'À faire ensemble', true),
      'Équité': ('Décembre', 'Équité, ce mois-ci', false),
    };
    for (final MapEntry(key: onglet, value: (titre, surtitre, foret)) in attendus.entries) {
      await tester.tap(find.text(onglet));
      await tester.pumpAndSettle();
      expect(_enTete(tester).titre, titre, reason: onglet);
      expect(_enTete(tester).surtitre, surtitre, reason: onglet);
      expect(_enTete(tester).foret, foret, reason: onglet);
    }
    // Se déconnecter reste joignable depuis l'en-tête, sur tous les onglets.
    expect(find.descendant(of: find.byType(SimoneEnTete), matching: find.byTooltip('Se déconnecter')), findsOneWidget);
  });

  testWidgets('la barre a cinq entrées, Cercle au centre sur le dôme, choisi au départ', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shell());
    final barre = find.byType(SimoneBarre);
    expect(barre, findsOneWidget);
    final libelles = tester.widget<SimoneBarre>(barre).destinations.map((d) => d.label);
    expect(libelles, ['Accueil', 'Planning', 'Cercle', 'Activités', 'Équité']);
    expect(tester.widget<SimoneBarre>(barre).centre, 2);
    expect(find.descendant(of: barre, matching: find.byType(SimoneSymbole)), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Cercle')), isSemantics(isSelected: true));
    handle.dispose();
  });

  testWidgets('Accueil et Équité reçoivent le proche choisi dans Cercle', (tester) async {
    await tester.pumpWidget(_shell());
    for (final tab in ['Accueil', 'Équité']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
    }
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Accueil'));
    await tester.pumpAndSettle();
    expect(find.text('semaine de proche-1'), findsOneWidget);
    await tester.tap(find.text('Équité'));
    await tester.pumpAndSettle();
    expect(find.text('équité de proche-1'), findsOneWidget);
  });

  testWidgets('Activités a deux onglets, À venir et Journal', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('activités de proche-1'), findsOneWidget);
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-1'), findsOneWidget);
    await tester.tap(find.text('À venir'));
    await tester.pumpAndSettle();
    expect(find.text('activités de proche-1'), findsOneWidget);
  });

  testWidgets('Planning attend qu\'un proche soit choisi', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
  });

  testWidgets('le proche choisi dans Cercle est passé à Planning et Activités', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.text('planning de proche-1'), findsOneWidget);
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('activités de proche-1'), findsOneWidget);
  });

  testWidgets('Journal, onglet d\'Activités, attend un proche puis reçoit celui choisi dans Cercle', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-1'), findsOneWidget, reason: "Activités garde l'onglet Journal ouvert.");
  });

  testWidgets('Dicter ne paraît que sur Planning, une fois un proche choisi', (tester) async {
    await tester.pumpWidget(_shell());
    final dictate = find.byTooltip('Dicter');
    expect(dictate, findsNothing);
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pump();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Activités'));
    await tester.pumpAndSettle();
    expect(dictate, findsNothing);
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(dictate, findsOneWidget);
  });

  testWidgets("Dicter ouvre l'écran de dictée pour le proche choisi", (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dicter'));
    await tester.pumpAndSettle();
    expect(find.text('dictée pour proche-1'), findsOneWidget);
  });

  testWidgets('au retour de la dictée, le planning se recharge', (tester) async {
    final mounts = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => _CountingPlanning(mounts),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(appBar: AppBar(), body: Text('dictée pour $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    ));
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(mounts, hasLength(1));
    await tester.tap(find.byTooltip('Dicter'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('planning'), findsOneWidget);
    expect(mounts, hasLength(2));
  });

  testWidgets(
      'Lire un document n\'apparaît pas quand documentPage vaut null, même avec un proche',
      (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Lire un document'), findsNothing);
  });

  testWidgets(
      'avec documentPage, Lire un document apparaît, ouvre l\'écran et recharge le planning au retour',
      (tester) async {
    final mounts = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => _CountingPlanning(mounts),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(appBar: AppBar(), body: Text('dictée pour $id')),
        documentPage: (id) => Scaffold(appBar: AppBar(), body: Text('document pour $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    ));
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(mounts, hasLength(1));
    await tester.tap(find.byTooltip('Lire un document'));
    await tester.pumpAndSettle();
    expect(find.text('document pour proche-1'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('planning'), findsOneWidget);
    expect(mounts, hasLength(2));
  });

  test('fromFeatures branche Accueil et Équité sur les écrans de TasksFeature', () {
    // Pas de pumpWidget : les pages chargeraient leurs données par le réseau.
    final client = SupabaseClient('https://example.test', 'cle-publishable-de-test');
    addTearDown(client.dispose);
    final tasks = TasksFeature(client);
    final shell = FamilyShell.fromFeatures(
      FamilyFeatures(
        circle: CircleFeature(client),
        tasks: tasks,
        activities: ActivitiesFeature(client),
        journal: JournalFeature(client),
        subscription: SubscriptionFeature(client),
        dictation: DictationFeature(client, createTask: tasks.createTask),
      ),
      onSignOut: null,
    );

    expect(shell.weekPage('proche-1').runtimeType.toString(), 'WeekPage');
    expect(shell.equityPage('proche-1').runtimeType.toString(), 'EquityPage');
  });

  testWidgets(
      "sans chatPage, l'action Fil du cercle n'existe pas, même après le choix d'un proche",
      (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fil du cercle'), findsNothing);
  });

  testWidgets(
      "avec chatPage, l'action Fil du cercle apparaît après le choix d'un proche et ouvre le fil de ce proche",
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => Text('planning de $id'),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(appBar: AppBar(), body: Text('dictée pour $id')),
        chatPage: (id) => Scaffold(appBar: AppBar(), body: Text('fil de $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    ));
    expect(find.byTooltip('Fil du cercle'), findsNothing);

    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fil du cercle'), findsOneWidget);

    await tester.tap(find.byTooltip('Fil du cercle'));
    await tester.pumpAndSettle();
    expect(find.text('fil de proche-1'), findsOneWidget);
  });

  testWidgets(
      'sans recapsPage, l\'action Carnets du mois n\'existe pas, même après le choix d\'un proche',
      (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Carnets du mois'), findsNothing);
    expect(find.byIcon(Icons.auto_stories_outlined), findsNothing);
  });

  testWidgets(
      'avec recapsPage, l\'action Carnets du mois apparaît après le choix d\'un proche, ouvre l\'écran et ne recharge pas le planning au retour',
      (tester) async {
    final mounts = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => TextButton(
          onPressed: () => onSelected('proche-1'),
          child: const Text('Choisir Mamie'),
        ),
        tasksPage: (id) => _CountingPlanning(mounts),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(appBar: AppBar(), body: Text('dictée pour $id')),
        recapsPage: (id) => Scaffold(appBar: AppBar(), body: Text('carnets pour $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    ));
    expect(find.byTooltip('Carnets du mois'), findsNothing);
    expect(find.byIcon(Icons.auto_stories_outlined), findsNothing);

    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Carnets du mois'), findsOneWidget);

    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();
    expect(mounts, hasLength(1));

    await tester.tap(find.byTooltip('Carnets du mois'));
    await tester.pumpAndSettle();
    expect(find.text('carnets pour proche-1'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('planning'), findsOneWidget);
    expect(mounts, hasLength(1));
  });
}
