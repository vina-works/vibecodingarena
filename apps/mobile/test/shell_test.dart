import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
  paywallPage: (id, audience) => Text('paywall de $id'),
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
        dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
        subscriptionGate: _activeGate,
        onSignOut: () {},
      ),
    );

void main() {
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

  testWidgets('Journal attend un proche, puis reçoit celui choisi dans Cercle', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
    await tester.tap(find.text('Cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    expect(find.text('journal de proche-1'), findsOneWidget);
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
    await tester.tap(find.text('Journal'));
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
}
