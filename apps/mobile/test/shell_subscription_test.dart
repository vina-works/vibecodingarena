import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_mobile/shell.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';

/// Faux backend en mémoire : l'abonnement de chaque personne aidée et le rôle de l'utilisateur.
/// Une réponse peut être retenue (`hold`) pour jouer deux lectures qui se croisent.
class _FakeBackend {
  final subscriptions = <String, Result<Subscription>>{};
  final principalOf = <String>{};
  final reads = <String>[];
  final roleReads = <String>[];
  final held = <String, Completer<void>>{};
  Result<bool>? roleResult;

  void put(String id, {String? status, DateTime? trialEndsAt}) =>
      subscriptions[id] = Result.ok(Subscription(careRecipientId: id, status: status, trialEndsAt: trialEndsAt));

  void hold(String id) => held[id] = Completer<void>();

  Future<Result<Subscription>> getSubscription({required String careRecipientId}) async {
    reads.add(careRecipientId);
    final wait = held[careRecipientId];
    final answer = subscriptions[careRecipientId] ?? const Result.err(AppError(AppErrorCode.notFound, 'Introuvable.'));
    if (wait != null) await wait.future;
    return answer;
  }

  Future<Result<bool>> isPrincipal(String careRecipientId) async {
    roleReads.add(careRecipientId);
    return roleResult ?? Result.ok(principalOf.contains(careRecipientId));
  }
}

final _now = DateTime.utc(2026, 12, 6, 12);

/// Un écran d'abonnement de test : son texte, et un « Actualiser » qui relit l'abonnement.
class _FakePaywall extends StatelessWidget {
  const _FakePaywall({required this.text, required this.read});

  final String text;
  final Future<void> Function() read;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(text),
          TextButton(onPressed: read, child: const Text('Actualiser')),
        ],
      );
}

Widget _app(_FakeBackend backend) => MaterialApp(
      home: FamilyShell(
        circlePage: (onSelected) => Column(
          children: [
            TextButton(onPressed: () => onSelected('mamie'), child: const Text('Choisir Mamie')),
            TextButton(onPressed: () => onSelected('papi'), child: const Text('Choisir Papi')),
          ],
        ),
        tasksPage: (id) => Text('planning de $id'),
        activitiesPage: (id) => Text('activités de $id'),
        journalPage: (id) => Text('journal de $id'),
        weekPage: (id) => Text('semaine de $id'),
        equityPage: (id) => Text('équité de $id'),
        dictationPage: (id) => Scaffold(appBar: AppBar(), body: Text('dictée pour $id')),
        documentPage: (id) => Scaffold(appBar: AppBar(), body: Text('document pour $id')),
        subscriptionGate: SubscriptionGate(
          getSubscription: backend.getSubscription,
          isPrincipal: backend.isPrincipal,
          paywallPage: (id, audience, onSubscriptionRead) => _FakePaywall(
            text: 'paywall de $id pour ${audience.name}',
            // Comme le vrai écran : lit l'abonnement, rend son état au cadre, jamais sur une erreur.
            read: () async {
              final result = await backend.getSubscription(careRecipientId: id);
              if (result case Ok(:final value)) onSubscriptionRead(value.stateAt(_now));
            },
          ),
          now: () => _now,
        ),
        onSignOut: () {},
      ),
    );

Future<void> _choose(WidgetTester tester, String who) async {
  await tester.tap(find.text('Choisir $who'));
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  late _FakeBackend backend;
  setUp(() => backend = _FakeBackend());

  testWidgets('avec un abonnement actif, rien ne change : Planning et Activités avec son Journal s\'affichent', (tester) async {
    backend.put('mamie', status: 'active');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');

    await _openTab(tester, 'Planning');
    expect(find.text('planning de mamie'), findsOneWidget);
    await _openTab(tester, 'Activités');
    expect(find.text('activités de mamie'), findsOneWidget);
    await _openTab(tester, 'Journal');
    expect(find.text('journal de mamie'), findsOneWidget);
    expect(find.textContaining('paywall'), findsNothing);
    expect(find.textContaining("d'essai"), findsNothing);
    expect(backend.roleReads, isEmpty, reason: "le rôle ne sert qu'à l'écran d'abonnement");
    expect(backend.reads, ['mamie'], reason: 'un abonnement actif ne se relit pas à chaque onglet');
  });

  testWidgets('pendant l\'essai, le bandeau annonce les jours restants au-dessus des onglets', (tester) async {
    backend.put('mamie', trialEndsAt: _now.add(const Duration(days: 9, hours: 3)));
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');

    for (final tab in ['Planning', 'Activités']) {
      await _openTab(tester, tab);
      expect(find.text("Il te reste 10 jours d'essai"), findsOneWidget, reason: tab);
    }
    expect(backend.roleReads, isEmpty);
    expect(find.text('activités de mamie'), findsOneWidget);
  });

  testWidgets('sans accès actif, l\'aidant principal voit le paywall à la place des onglets de la personne aidée', (tester) async {
    backend
      ..put('mamie', trialEndsAt: _now.subtract(const Duration(days: 1)))
      ..principalOf.add('mamie');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');

    for (final tab in ['Accueil', 'Équité', 'Planning', 'Activités']) {
      await _openTab(tester, tab);
      // Un seul écran d'abonnement à la fois, celui de l'onglet affiché.
      expect(find.text('paywall de mamie pour principal'), findsOneWidget, reason: tab);
    }
    await _openTab(tester, 'Journal');
    expect(find.text('paywall de mamie pour principal'), findsOneWidget, reason: 'Journal');
    expect(find.text('planning de mamie'), findsNothing);
    expect(find.text('activités de mamie'), findsNothing);
    expect(find.text('journal de mamie'), findsNothing);
    // Même les onglets hors écran : un seul écran d'abonnement est monté.
    expect(find.textContaining('paywall', skipOffstage: false), findsOneWidget);
  });

  testWidgets('sans accès actif, un membre voit le paywall de membre', (tester) async {
    backend.put('mamie', status: 'canceled');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    expect(find.text('paywall de mamie pour member'), findsOneWidget);
  });

  testWidgets('sans accès actif, l\'onglet Cercle et son sélecteur restent accessibles', (tester) async {
    backend.put('mamie', status: 'canceled');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    await _openTab(tester, 'Cercle');

    expect(find.text('Choisir Papi'), findsOneWidget);
    expect(find.text('Choisir Mamie'), findsOneWidget);
  });

  testWidgets('sans accès actif, ni Dicter ni Lire un document ne sont proposés', (tester) async {
    backend.put('mamie', status: 'canceled');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    expect(find.byTooltip('Dicter'), findsNothing);
    expect(find.byTooltip('Lire un document'), findsNothing);
  });

  testWidgets('changer de personne aidée recharge l\'état d\'abonnement', (tester) async {
    backend
      ..put('mamie', status: 'active')
      ..put('papi', status: 'canceled')
      ..principalOf.add('papi');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    expect(find.text('planning de mamie'), findsOneWidget);

    await _openTab(tester, 'Cercle');
    await _choose(tester, 'Papi');
    await _openTab(tester, 'Planning');

    expect(backend.reads, containsAllInOrder(['mamie', 'papi']));
    expect(find.text('paywall de papi pour principal'), findsOneWidget);
    expect(find.text('planning de mamie'), findsNothing);

    await _openTab(tester, 'Cercle');
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    expect(find.text('planning de mamie'), findsOneWidget);
    expect(find.textContaining('paywall'), findsNothing);
  });

  testWidgets('choisir deux fois la même personne ne relit pas l\'abonnement', (tester) async {
    backend.put('mamie', status: 'active');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _choose(tester, 'Mamie');

    expect(backend.reads, ['mamie']);
  });

  testWidgets('une réponse tardive pour l\'ancienne personne ne remplace pas l\'état de la nouvelle', (tester) async {
    backend
      ..put('mamie', status: 'canceled')
      ..put('papi', status: 'active')
      ..hold('mamie');
    await tester.pumpWidget(_app(backend));
    // Le rond de chargement tourne tant qu'une lecture est retenue : pas de pumpAndSettle ici.
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pump();
    await _choose(tester, 'Papi');
    // Planning de Papi est ouvert avant la réponse tardive : aucun toucher d'onglet ne la rattrape ensuite.
    await _openTab(tester, 'Planning');
    backend.held['mamie']!.complete();
    await tester.pumpAndSettle();

    expect(find.text('planning de papi'), findsOneWidget);
    expect(find.textContaining('paywall'), findsNothing);
  });

  testWidgets('avant la première réponse, aucun onglet protégé ne s\'affiche', (tester) async {
    backend
      ..put('mamie', status: 'active')
      ..hold('mamie');
    await tester.pumpWidget(_app(backend));
    await tester.tap(find.text('Choisir Mamie'));
    await tester.pump();
    await tester.tap(find.text('Planning'));
    await tester.pump();

    expect(find.text('planning de mamie'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    backend.held['mamie']!.complete();
    await tester.pumpAndSettle();
    expect(find.text('planning de mamie'), findsOneWidget);
  });

  testWidgets('une lecture en erreur ne donne pas l\'accès : l\'écran d\'abonnement s\'affiche', (tester) async {
    // Aucun abonnement connu pour « mamie » : la lecture répond « introuvable ».
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    expect(find.text('planning de mamie'), findsNothing);
    expect(find.text('paywall de mamie pour member'), findsOneWidget);
  });

  testWidgets('quand le rôle ne se lit pas, le cadre propose de réessayer au lieu de deviner', (tester) async {
    backend
      ..put('mamie', status: 'canceled')
      ..roleResult = const Result.err(AppError(AppErrorCode.unexpected, 'Le rôle est illisible.'));
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    expect(find.text('Le rôle est illisible.'), findsOneWidget);
    expect(find.textContaining('paywall'), findsNothing);

    backend
      ..roleResult = null
      ..principalOf.add('mamie');
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('paywall de mamie pour principal'), findsOneWidget);
  });

  testWidgets('au retour dans l\'app après le paiement, les onglets reviennent', (tester) async {
    backend
      ..put('mamie', status: 'canceled')
      ..principalOf.add('mamie');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    expect(find.text('paywall de mamie pour principal'), findsOneWidget);

    backend.put('mamie', status: 'active');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('planning de mamie'), findsOneWidget);
    expect(find.textContaining('paywall'), findsNothing);
  });

  group("« Actualiser » de l'écran d'abonnement rouvre les onglets (#317)", () {
    Future<void> blockedOnPlanning(WidgetTester tester) async {
      backend
        ..put('mamie', status: 'canceled')
        ..principalOf.add('mamie');
      await tester.pumpWidget(_app(backend));
      await _choose(tester, 'Mamie');
      await _openTab(tester, 'Planning');
      expect(find.text('paywall de mamie pour principal'), findsOneWidget);
    }

    testWidgets('après le paiement, « Actualiser » ouvre Planning sans toucher un onglet', (tester) async {
      await blockedOnPlanning(tester);

      backend.put('mamie', status: 'active');
      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();

      expect(find.text('planning de mamie'), findsOneWidget);
      expect(find.textContaining('paywall'), findsNothing);
      expect(find.byTooltip('Dicter'), findsOneWidget);
    });

    testWidgets('sur Activités, « Actualiser » ouvre À venir et le Journal', (tester) async {
      await blockedOnPlanning(tester);
      await _openTab(tester, 'Activités');

      backend.put('mamie', status: 'active');
      await tester.tap(find.text('Actualiser').first);
      await tester.pumpAndSettle();

      expect(find.text('activités de mamie'), findsOneWidget);
      expect(find.textContaining('paywall'), findsNothing);
      await _openTab(tester, 'Journal');
      expect(find.text('journal de mamie'), findsOneWidget);
    });

    testWidgets('un essai redevenu en cours ouvre aussi les onglets, avec son bandeau', (tester) async {
      await blockedOnPlanning(tester);

      backend.put('mamie', trialEndsAt: _now.add(const Duration(days: 4, hours: 1)));
      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();

      expect(find.text('planning de mamie'), findsOneWidget);
      expect(find.text("Il te reste 5 jours d'essai"), findsOneWidget);
    });

    testWidgets("tant que l'accès est arrêté, « Actualiser » laisse l'écran d'abonnement", (tester) async {
      await blockedOnPlanning(tester);

      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();

      expect(find.text('paywall de mamie pour principal'), findsOneWidget);
      expect(find.text('planning de mamie'), findsNothing);
    });

    testWidgets('une lecture en erreur ne rouvre rien', (tester) async {
      await blockedOnPlanning(tester);

      backend.subscriptions.remove('mamie');
      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();

      expect(find.text('paywall de mamie pour principal'), findsOneWidget);
      expect(find.text('planning de mamie'), findsNothing);
    });

    testWidgets('une lecture du cadre plus ancienne ne referme pas les onglets rouverts', (tester) async {
      await blockedOnPlanning(tester);

      // Le cadre relit (retour dans l'app) : sa réponse « arrêté » est encore en vol quand l'écran rouvre.
      backend.hold('mamie');
      final late = backend.held['mamie']!;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      backend
        ..put('mamie', status: 'active')
        ..held.remove('mamie');
      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();
      expect(find.text('planning de mamie'), findsOneWidget);

      late.complete();
      await tester.pumpAndSettle();
      expect(find.text('planning de mamie'), findsOneWidget);
      expect(find.textContaining('paywall'), findsNothing);
    });
  });

  testWidgets('sans personne aidée choisie, rien n\'est lu', (tester) async {
    await tester.pumpWidget(_app(backend));
    await _openTab(tester, 'Planning');

    expect(find.text('Crée ou choisis d\'abord un proche dans l\'onglet Cercle.'), findsOneWidget);
    expect(backend.reads, isEmpty);
  });

  testWidgets('toucher un onglet fermé relit l\'accès : l\'écran s\'ouvre dès que l\'abonnement est actif', (tester) async {
    backend
      ..put('mamie', status: 'canceled')
      ..principalOf.add('mamie');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    expect(find.text('paywall de mamie pour principal'), findsOneWidget);
    expect(backend.roleReads, ['mamie', 'mamie']);

    backend.put('mamie', status: 'active');
    await _openTab(tester, 'Planning');

    expect(find.text('planning de mamie'), findsOneWidget);
    expect(find.byTooltip('Dicter'), findsOneWidget);
  });

  testWidgets('une relecture en erreur ne ferme pas des écrans déjà ouverts', (tester) async {
    backend.put('mamie', status: 'active');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    backend.subscriptions.remove('mamie');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('planning de mamie'), findsOneWidget);
  });

  testWidgets("une relecture en erreur ne remplace pas l'écran d'abonnement par une erreur de rôle", (tester) async {
    backend
      ..put('mamie', status: 'canceled')
      ..principalOf.add('mamie');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    backend
      ..subscriptions.remove('mamie')
      ..roleResult = const Result.err(AppError(AppErrorCode.unexpected, 'Coupure.'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('paywall de mamie pour principal'), findsOneWidget);
    expect(find.text('Coupure.'), findsNothing);
  });

  testWidgets("changer de personne ferme les écrans de la précédente avant la réponse", (tester) async {
    backend
      ..put('mamie', status: 'active')
      ..put('papi', status: 'canceled')
      ..hold('papi');
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');
    await _openTab(tester, 'Cercle');
    await tester.tap(find.text('Choisir Papi'));
    await tester.pump();
    await tester.tap(find.text('Planning'));
    await tester.pump();

    expect(find.textContaining('planning de'), findsNothing);
    expect(find.byTooltip('Dicter'), findsNothing);
  });

  testWidgets("une lecture en erreur pour la nouvelle personne ne garde pas l'accès de la précédente", (tester) async {
    backend.put('mamie', status: 'active'); // aucun abonnement connu pour papi
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Cercle');
    await _choose(tester, 'Papi');
    await _openTab(tester, 'Planning');

    expect(find.text('planning de papi'), findsNothing);
    expect(find.text('paywall de papi pour member'), findsOneWidget);
  });

  testWidgets("un abonnement illisible n'empêche pas de reconnaître l'aidant principal", (tester) async {
    backend.principalOf.add('mamie'); // aucun abonnement connu pour mamie
    await tester.pumpWidget(_app(backend));
    await _choose(tester, 'Mamie');
    await _openTab(tester, 'Planning');

    expect(find.text('paywall de mamie pour principal'), findsOneWidget);
  });
}
