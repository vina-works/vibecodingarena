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

void main() {
  testWidgets('l\'onglet Cercle montre le fil du proche choisi, à côté du cercle', (tester) async {
    await tester.pumpWidget(_shell(messagesPage: (id) => Text('messages de $id')));

    expect(find.text('Le cercle'), findsWidgets);
    await tester.tap(find.widgetWithText(Tab, 'Messages'));
    await tester.pumpAndSettle();
    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Le cercle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Messages'));
    await tester.pumpAndSettle();

    expect(find.text('messages de proche-1'), findsOneWidget);
  });

  testWidgets('sans accès actif, le fil laisse place à l\'abonnement', (tester) async {
    await tester.pumpWidget(
      _shell(messagesPage: (id) => Text('messages de $id'), status: 'canceled'),
    );
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Messages'));
    await tester.pumpAndSettle();

    expect(find.text('messages de proche-1'), findsNothing);
    expect(find.text('paywall de proche-1'), findsOneWidget);
  });

  testWidgets('sans fil branché, l\'onglet Cercle reste le cercle seul', (tester) async {
    await tester.pumpWidget(_shell());

    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Choisir Mamie'), findsOneWidget);
  });
}
