import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/src/domain/entities/subscription.dart';
import 'package:vca_subscription/src/presentation/paywall_page.dart';
import 'package:vca_subscription/src/presentation/trial_banner.dart';

final _now = DateTime.utc(2026, 12, 6, 12);

const _empty = Subscription(careRecipientId: 'proche-1');
final _trialLeft5 = Subscription(careRecipientId: 'proche-1', trialEndsAt: _now.add(const Duration(days: 5)));
final _expired = Subscription(careRecipientId: 'proche-1', trialEndsAt: _now.subtract(const Duration(days: 1)));
final _pastDue = Subscription(
  careRecipientId: 'proche-1',
  status: 'past_due',
  trialEndsAt: _now.subtract(const Duration(days: 20)),
);
final _active = Subscription(
  careRecipientId: 'proche-1',
  status: 'active',
  trialEndsAt: _now.subtract(const Duration(days: 1)),
);

/// Les use cases sont des fonctions : un test les remplace par des fermetures qui notent les appels.
class _Harness {
  _Harness(this.subscription);

  Result<Subscription> subscription;
  Result<void> checkout = const Result.ok(null);
  Result<void> portal = const Result.ok(null);
  final calls = <String>[];

  /// Lectures en attente : tant qu'il y en a, chaque lecture attend la suivante de la file,
  /// pour qu'un test rende les réponses dans le désordre.
  final pendingReads = <Completer<Result<Subscription>>>[];

  Future<Result<Subscription>> get({required String careRecipientId}) async {
    calls.add('get:$careRecipientId');
    if (pendingReads.isNotEmpty) return pendingReads.removeAt(0).future;
    return subscription;
  }

  /// Quand il est posé, le paiement attend sa fin : un test peut regarder l'écran « en cours ».
  Completer<void>? checkoutGate;

  Future<Result<void>> startCheckout({required String careRecipientId}) async {
    calls.add('checkout:$careRecipientId');
    await checkoutGate?.future;
    return checkout;
  }

  Future<Result<void>> openPortal({required String careRecipientId}) async {
    calls.add('portal:$careRecipientId');
    return portal;
  }

  /// Les états rendus au cadre de l'app, dans l'ordre.
  final reported = <SubscriptionState>[];

  Widget page(PaywallAudience audience) => MaterialApp(
    home: PaywallPage(
      careRecipientId: 'proche-1',
      careRecipientName: 'Simone',
      audience: audience,
      getSubscription: get,
      startCheckout: startCheckout,
      openBillingPortal: openPortal,
      now: () => _now,
      onSubscriptionRead: reported.add,
    ),
  );
}

Future<_Harness> _open(WidgetTester tester, PaywallAudience audience, Subscription subscription) async {
  final h = _Harness(Result.ok(subscription));
  await tester.pumpWidget(h.page(audience));
  await tester.pumpAndSettle();
  return h;
}

void main() {
  group("aidant principal, essai terminé", () {
    testWidgets("propose « S'abonner » et ouvre le paiement pour la personne aidée", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);

      expect(find.textContaining('essai est terminé'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, "S'abonner"));
      await tester.pumpAndSettle();

      expect(h.calls, ['get:proche-1', 'checkout:proche-1']);
      expect(find.textContaining('navigateur'), findsOneWidget);
    });

    testWidgets("tutoie et cite la personne aidée", (tester) async {
      await _open(tester, PaywallAudience.principal, _expired);
      expect(find.textContaining('Simone'), findsOneWidget);
      expect(find.textContaining('abonne-toi'), findsOneWidget);
    });

    testWidgets("un échec du paiement s'affiche en phrase, et le bouton reste disponible", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      h.checkout = const Result.err(AppError(AppErrorCode.forbidden, "Seul l'aidant principal peut s'abonner."));

      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();

      expect(find.text("Seul l'aidant principal peut s'abonner."), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    });

    testWidgets("le bouton se désactive pendant l'ouverture, pas de double paiement", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      h.checkoutGate = Completer<void>();
      await tester.tap(find.text("S'abonner"));
      await tester.pump();

      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      h.checkoutGate!.complete();
      await tester.pumpAndSettle();
      expect(h.calls.where((c) => c.startsWith('checkout')).length, 1);
    });
  });

  group('membre du cercle, essai terminé', () {
    testWidgets("dit de demander à l'aidant principal, sans aucun bouton d'achat", (tester) async {
      await _open(tester, PaywallAudience.member, _expired);

      expect(
        find.text("Demande à l'aidant principal de s'abonner pour continuer à utiliser le cercle de Simone."),
        findsOneWidget,
      );
      expect(find.text("S'abonner"), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('compte Aîné, essai terminé', () {
    testWidgets('vouvoie, sans prix ni bouton', (tester) async {
      await _open(tester, PaywallAudience.elder, _expired);

      expect(
        find.text(
          "Vous n'avez rien à faire pour l'instant. La personne de votre famille qui s'occupe de vous doit s'abonner.",
        ),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text("S'abonner"), findsNothing);
      expect(find.textContaining('€'), findsNothing);
      // Ni tutoiement, ni demande d'achat.
      expect(find.textContaining(RegExp(r'\b(te|ton|ta|toi|abonne-toi)\b')), findsNothing);
    });
  });

  group('essai en cours', () {
    testWidgets("montre le bandeau, et le bouton « S'abonner » à l'aidant principal seulement", (tester) async {
      await _open(tester, PaywallAudience.principal, _trialLeft5);
      expect(find.text("Il te reste 5 jours d'essai"), findsOneWidget);
      expect(find.text("S'abonner"), findsOneWidget);
    });

    testWidgets('le membre voit le bandeau, sans bouton', (tester) async {
      await _open(tester, PaywallAudience.member, _trialLeft5);
      expect(find.text("Il te reste 5 jours d'essai"), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    // Décision d'Antoine (6 décembre) : le bandeau d'essai ne s'affiche qu'à la famille.
    testWidgets("le compte Aîné ne voit ni bandeau ni jours restants, ni bouton", (tester) async {
      await _open(tester, PaywallAudience.elder, _trialLeft5);
      expect(find.byType(TrialBanner), findsNothing);
      expect(find.textContaining(RegExp(r"essai|\bjours?\b", caseSensitive: false)), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets("un essai qui finit dans 3 heures compte encore pour 1 jour", (tester) async {
      await _open(
        tester,
        PaywallAudience.principal,
        Subscription(careRecipientId: 'p', trialEndsAt: _now.add(const Duration(hours: 3))),
      );
      expect(find.text("Il te reste 1 jour d'essai"), findsOneWidget);
    });
  });

  group('abonnement actif', () {
    testWidgets("l'aidant principal gère l'abonnement dans le portail", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _active);

      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
      expect(find.text("S'abonner"), findsNothing);
      await tester.tap(find.text("Gérer l'abonnement"));
      await tester.pumpAndSettle();

      expect(h.calls, ['get:proche-1', 'portal:proche-1']);
    });

    testWidgets("un membre ou le compte Aîné n'a aucun bouton", (tester) async {
      for (final audience in [PaywallAudience.member, PaywallAudience.elder]) {
        await _open(tester, audience, _active);
        expect(find.byType(FilledButton), findsNothing, reason: '$audience');
        expect(find.textContaining('actif'), findsOneWidget, reason: '$audience');
      }
    });
  });

  group("chargement et erreurs", () {
    testWidgets("montre un indicateur pendant la lecture", (tester) async {
      final h = _Harness(Result.ok(_expired));
      await tester.pumpWidget(h.page(PaywallAudience.principal));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('une erreur de lecture se dit en phrase et se réessaie', (tester) async {
      final h = _Harness(
        const Result.err(AppError(AppErrorCode.unexpected, "L'abonnement n'a pas pu être lu. Réessaie.")),
      );
      await tester.pumpWidget(h.page(PaywallAudience.principal));
      await tester.pumpAndSettle();

      expect(find.text("L'abonnement n'a pas pu être lu. Réessaie."), findsOneWidget);
      h.subscription = Result.ok(_expired);
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(find.text("S'abonner"), findsOneWidget);
      expect(h.calls.where((c) => c.startsWith('get')).length, 2);
    });
  });

  group('retour du navigateur', () {
    testWidgets("relit l'abonnement quand l'app revient au premier plan", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();
      h.subscription = Result.ok(_active);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
    });

    testWidgets('« Actualiser » relit aussi, pour le web où il n\'y a pas de retour au premier plan', (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      h.subscription = Result.ok(_active);
      await tester.tap(find.text("Actualiser"));
      await tester.pumpAndSettle();
      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
    });
  });

  testWidgets('sans date ni statut, un abonnement vide est expiré', (tester) async {
    await _open(tester, PaywallAudience.member, _empty);
    expect(find.textContaining("Demande à l'aidant principal"), findsOneWidget);
  });

  group('abonnement à régler (past_due, unpaid, paused)', () {
    testWidgets("l'aidant principal ouvre le portail, Checkout refuserait un second abonnement", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _pastDue);

      expect(find.text("S'abonner"), findsNothing);
      expect(find.text("Pour continuer à utiliser le cercle de Simone, règle ton abonnement."), findsOneWidget);
      await tester.tap(find.text("Gérer l'abonnement"));
      await tester.pumpAndSettle();

      expect(h.calls, ['get:proche-1', 'portal:proche-1']);
      expect(find.textContaining('portail'), findsOneWidget);
    });

    testWidgets("un membre est renvoyé à l'aidant principal, sans bouton", (tester) async {
      await _open(tester, PaywallAudience.member, _pastDue);
      expect(
        find.text("Demande à l'aidant principal de régler l'abonnement pour continuer à utiliser le cercle de Simone."),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('déjà abonné (409)', () {
    testWidgets("relit l'abonnement d'office : le webhook a peut-être écrit entre-temps", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      h.checkout = const Result.err(AppError(AppErrorCode.conflict, 'Un abonnement est déjà en cours.'));
      h.subscription = Result.ok(_active);

      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();

      expect(h.calls, ['get:proche-1', 'checkout:proche-1', 'get:proche-1']);
      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
      expect(find.textContaining("existe déjà"), findsNothing);
    });

    testWidgets("si la relecture est encore expirée, la phrase explique et reste affichée", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      h.checkout = const Result.err(AppError(AppErrorCode.conflict, 'Un abonnement est déjà en cours.'));

      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();

      expect(h.calls, ['get:proche-1', 'checkout:proche-1', 'get:proche-1']);
      expect(find.text("Un abonnement existe déjà pour ce cercle. Actualise dans un instant."), findsOneWidget);
      expect(find.text("S'abonner"), findsOneWidget);
    });
  });

  group("rappel vers le cadre de l'app (#317)", () {
    testWidgets("annonce l'état de chaque lecture réussie : chargement, « Actualiser », retour au premier plan", (
      tester,
    ) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      expect(h.reported.map((s) => s.runtimeType), [SubscriptionExpired]);

      h.subscription = Result.ok(_active);
      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();
      expect(h.reported.map((s) => s.runtimeType), [SubscriptionExpired, SubscriptionActive]);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(h.reported, hasLength(3));
    });

    testWidgets("« Réessayer » après une erreur de lecture annonce l'état, la lecture en erreur ne dit rien", (
      tester,
    ) async {
      final h = _Harness(const Result.err(AppError(AppErrorCode.unexpected, 'Illisible.')));
      await tester.pumpWidget(h.page(PaywallAudience.elder));
      await tester.pumpAndSettle();
      expect(h.reported, isEmpty);

      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(h.reported, isEmpty, reason: 'une seconde lecture en erreur ne dit rien non plus');

      h.subscription = Result.ok(_active);
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(h.reported.single, isA<SubscriptionActive>());
    });

    testWidgets("l'état annoncé suit l'heure de l'écran : l'essai en cours reste un essai", (tester) async {
      final h = await _open(tester, PaywallAudience.member, _trialLeft5);
      expect(h.reported.single, isA<TrialInProgress>());
    });

    testWidgets("une réponse dépassée par une plus récente n'est pas annoncée", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      final older = Completer<Result<Subscription>>();
      final newer = Completer<Result<Subscription>>();
      h.pendingReads.addAll([older, newer]);
      for (var i = 0; i < 2; i++) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
      newer.complete(Result.ok(_active));
      await tester.pumpAndSettle();
      older.complete(Result.ok(_expired));
      await tester.pumpAndSettle();

      expect(h.reported.map((s) => s.runtimeType), [SubscriptionExpired, SubscriptionActive]);
    });
  });

  group('lectures qui se croisent', () {
    testWidgets("une réponse ancienne n'écrase pas une réponse plus récente", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      final older = Completer<Result<Subscription>>();
      final newer = Completer<Result<Subscription>>();
      h.pendingReads.addAll([older, newer]);

      // Deux retours au premier plan de suite : deux lectures en vol.
      for (var i = 0; i < 2; i++) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
      newer.complete(Result.ok(_active));
      await tester.pumpAndSettle();
      older.complete(Result.ok(_expired));
      await tester.pumpAndSettle();

      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
      expect(find.text("S'abonner"), findsNothing);
    });
  });

  group('messages qui ne restent pas', () {
    testWidgets("le message d'ouverture et l'erreur disparaissent quand la relecture réussit", (tester) async {
      final h = await _open(tester, PaywallAudience.principal, _expired);
      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();
      expect(find.textContaining('navigateur'), findsOneWidget);
      h.checkout = const Result.err(AppError(AppErrorCode.unexpected, 'Le paiement a échoué.'));
      await tester.tap(find.text("S'abonner"));
      await tester.pumpAndSettle();
      expect(find.text('Le paiement a échoué.'), findsOneWidget);
      h.subscription = Result.ok(_active);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Ton abonnement est actif.'), findsOneWidget);
      expect(find.textContaining('navigateur'), findsNothing);
      expect(find.text('Le paiement a échoué.'), findsNothing);
    });
  });

  group('compte Aîné : jamais un mot de tutoiement', () {
    final tutoiement = RegExp(r"\b(tu|te|t'|ton|ta|tes|toi)\b|Réessaie\b|Reconnecte|-toi\b", caseSensitive: false);

    testWidgets("dans aucun état, même quand la lecture échoue avec une phrase d'aidant", (tester) async {
      final cases = <Result<Subscription>>[
        Result.ok(_expired),
        Result.ok(_trialLeft5),
        Result.ok(_active),
        Result.ok(_pastDue),
        const Result.err(AppError(AppErrorCode.unexpected, "L'abonnement n'a pas pu être lu. Réessaie.")),
        const Result.err(AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.')),
      ];
      for (final subscription in cases) {
        // Démonte l'écran du cas précédent : sinon son état, déjà chargé, resterait.
        await tester.pumpWidget(const SizedBox());
        final h = _Harness(subscription);
        await tester.pumpWidget(h.page(PaywallAudience.elder));
        await tester.pumpAndSettle();

        final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
        expect(texts.where(tutoiement.hasMatch), isEmpty, reason: '$texts');
        expect(find.byType(FilledButton), findsNothing);
      }
    });

    testWidgets("une erreur de lecture se dit au vouvoiement et se réessaie", (tester) async {
      final h = _Harness(
        const Result.err(AppError(AppErrorCode.unexpected, "L'abonnement n'a pas pu être lu. Réessaie.")),
      );
      await tester.pumpWidget(h.page(PaywallAudience.elder));
      await tester.pumpAndSettle();

      expect(find.textContaining('Réessayez'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
    });
  });

  group('mobile 375 px, texte agrandi', () {
    for (final audience in PaywallAudience.values) {
      for (final subscription in [_expired, _trialLeft5, _active, _pastDue]) {
        testWidgets('$audience sans débordement', (tester) async {
          tester.view.physicalSize = const Size(375 * 2, 667 * 2);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          final h = _Harness(Result.ok(subscription));
          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(size: Size(375, 667), textScaler: TextScaler.linear(2)),
              child: h.page(audience),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
