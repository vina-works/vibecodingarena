import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/shell.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';

SubscriptionGate _gate(String status) => SubscriptionGate(
  getSubscription: ({required careRecipientId}) async =>
      Result.ok(Subscription(careRecipientId: careRecipientId, status: status)),
  isPrincipal: (_) async => const Result.ok(true),
  paywallPage: (id, audience, _) => Text('paywall de $id'),
);

Widget _shell({Widget Function(String id)? messagesPage, String status = 'active'}) => MaterialApp(
  home: FamilyShell(
    circlePage: (onSelected) => TextButton(
      onPressed: () => onSelected('proche-1'),
      child: const Text('Choisir Mamie'),
    ),
    messagesPage: messagesPage,
    tasksPage: (id) => Text('planning de $id'),
    activitiesPage: (id) => Text('activités de $id'),
    journalPage: (id) => Text('journal de $id'),
    weekPage: (id) => Text('semaine de $id'),
    equityPage: (id) => Text('équité de $id'),
    dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
    subscriptionGate: _gate(status),
    onSignOut: () {},
  ),
);

/// Compte ses montages : un cercle remonté aurait perdu sa saisie et son choix.
class _CountingCircle extends StatefulWidget {
  const _CountingCircle(this.onSelected, this.mounts);
  final ValueChanged<String?> onSelected;
  final List<int> mounts;

  @override
  State<_CountingCircle> createState() => _CountingCircleState();
}

class _CountingCircleState extends State<_CountingCircle> {
  @override
  void initState() {
    super.initState();
    widget.mounts.add(1);
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => widget.onSelected('proche-1'),
    child: const Text('Choisir Mamie'),
  );
}

const _openCircle = 'Proches, membres et réglages';
const _backToMessages = 'Revenir au fil';

void main() {
  testWidgets('sans proche choisi, l\'onglet Cercle montre le choix du proche, pas un fil vide', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(messagesPage: (id) => Text('messages de $id')));

    expect(find.text('Choisir Mamie'), findsOneWidget);
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byTooltip(_backToMessages), findsNothing);
  });

  testWidgets('une fois le proche choisi, le fil devient l\'écran principal de Cercle', (
    tester,
  ) async {
    await tester.pumpWidget(_shell(messagesPage: (id) => Text('messages de $id')));
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();

    expect(find.text('messages de proche-1'), findsOneWidget);
    expect(find.text('Choisir Mamie'), findsNothing);
  });

  testWidgets('l\'en-tête ouvre le cercle puis ramène au fil, sans remonter le cercle', (
    tester,
  ) async {
    final mounts = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FamilyShell(
          circlePage: (onSelected) => _CountingCircle(onSelected, mounts),
          messagesPage: (id) => Text('messages de $id'),
          tasksPage: (id) => Text('planning de $id'),
          activitiesPage: (id) => Text('activités de $id'),
          journalPage: (id) => Text('journal de $id'),
          weekPage: (id) => Text('semaine de $id'),
          equityPage: (id) => Text('équité de $id'),
          dictationPage: (id) => Scaffold(body: Text('dictée pour $id')),
          subscriptionGate: _gate('active'),
          onSignOut: () {},
        ),
      ),
    );
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(_openCircle));
    await tester.pumpAndSettle();
    expect(find.text('Choisir Mamie'), findsOneWidget);
    expect(find.text('messages de proche-1'), findsNothing);

    await tester.tap(find.byTooltip(_backToMessages));
    await tester.pumpAndSettle();
    expect(find.text('messages de proche-1'), findsOneWidget);
    expect(mounts, hasLength(1));
  });

  testWidgets('l\'accès au cercle ne paraît que sur l\'onglet Cercle', (tester) async {
    await tester.pumpWidget(_shell(messagesPage: (id) => Text('messages de $id')));
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planning'));
    await tester.pumpAndSettle();

    expect(find.byTooltip(_openCircle), findsNothing);
  });

  testWidgets('sans accès actif, le fil laisse place à l\'abonnement, le cercle reste joignable', (
    tester,
  ) async {
    await tester.pumpWidget(
      _shell(messagesPage: (id) => Text('messages de $id'), status: 'canceled'),
    );
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();

    expect(find.text('messages de proche-1'), findsNothing);
    expect(find.text('paywall de proche-1'), findsOneWidget);

    await tester.tap(find.byTooltip(_openCircle));
    await tester.pumpAndSettle();
    expect(find.text('Choisir Mamie'), findsOneWidget);
  });

  testWidgets('sans fil branché, l\'onglet Cercle reste le cercle seul', (tester) async {
    await tester.pumpWidget(_shell());
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();

    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Choisir Mamie'), findsOneWidget);
    expect(find.byTooltip(_openCircle), findsNothing);
  });
}
