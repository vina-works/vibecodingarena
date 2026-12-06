import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/src/data/repositories/supabase_visit_repository.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_visit_repository.dart';

PendingVisit _visit(String id, DateTime startsAt, {String location = ''}) =>
    PendingVisit(
      activityId: id,
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
      location: location,
    );

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.status, this.body);
  final int status;
  final Object? body;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    await request.finalize().bytesToString();
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  group('use cases', () {
    test(
      'la liste est triée de la visite la plus proche à la plus lointaine',
      () async {
        final repo = FakeVisitRepository()
          ..pending.addAll([
            _visit('b', DateTime(2026, 12, 12, 10)),
            _visit('a', DateTime(2026, 12, 9, 10)),
          ]);
        final res = await makeListMyPendingVisits(repository: repo)(
          careRecipientId: 'cr-1',
        );
        expect(
          res.when(
            ok: (v) => v.map((e) => e.activityId).toList(),
            err: (_) => [],
          ),
          ['a', 'b'],
        );
      },
    );

    test('sans personne aidée choisie : une phrase, aucun appel', () async {
      final res = await makeListMyPendingVisits(
        repository: FakeVisitRepository(),
      )(careRecipientId: '');
      expect(res.isOk, isFalse);
    });

    test(
      'retirer une visite la sort de la liste ; un identifiant vide est refusé',
      () async {
        final repo = FakeVisitRepository()
          ..pending.add(_visit('a', DateTime(2026, 12, 9, 10)));
        final withdraw = makeWithdrawVisit(repository: repo);
        expect((await withdraw(activityId: '  ')).isOk, isFalse);
        expect((await withdraw(activityId: 'a')).isOk, isTrue);
        expect(repo.withdrawn, ['a']);
        expect(repo.pending, isEmpty);
      },
    );
  });

  group('data', () {
    SupabaseClient client(http.Client h) => SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: h,
    );

    test('withdraw_visit : appelle la fonction avec p_activity_id', () async {
      final fake = _FakeHttp(200, null);
      final c = client(fake);
      addTearDown(c.dispose);
      final res = await SupabaseVisitRepository(
        c,
      ).withdrawVisit(activityId: 'act-1');
      expect(res.isOk, isTrue);
      expect(fake.requests.single.url.path, endsWith('/rpc/withdraw_visit'));
    });

    test(
      'withdraw_visit : la phrase de la base est rendue, sans trace',
      () async {
        final fake = _FakeHttp(400, {
          'code': '22023',
          'message': 'La personne a déjà répondu à cette visite.',
        });
        final c = client(fake);
        addTearDown(c.dispose);
        final res = await SupabaseVisitRepository(
          c,
        ).withdrawVisit(activityId: 'act-1');
        expect(
          res.when(ok: (_) => '', err: (e) => e.message),
          'La personne a déjà répondu à cette visite.',
        );
        expect(
          withdrawVisitErrorFrom(Exception('boom')).message,
          "La visite n'a pas pu être retirée. Réessaie.",
        );
      },
    );

    test('la liste sans session : une erreur claire, sans requête', () async {
      final fake = _FakeHttp(200, <Object?>[]);
      final c = client(fake);
      addTearDown(c.dispose);
      final res = await SupabaseVisitRepository(
        c,
      ).listMyPendingVisits(careRecipientId: 'cr-1');
      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.unauthenticated,
      );
      expect(fake.requests, isEmpty);
    });
  });

  group('section « Mes visites proposées »', () {
    Widget harness(FakeVisitRepository repo, {int reloadKey = 0}) =>
        MaterialApp(
          home: Scaffold(
            body: MyPendingVisitsSection(
              careRecipientId: 'cr-1',
              listMyPendingVisits: makeListMyPendingVisits(repository: repo),
              withdrawVisit: makeWithdrawVisit(repository: repo),
              reloadKey: reloadKey,
            ),
          ),
        );

    testWidgets('aucune visite en attente : la section disparaît', (
      tester,
    ) async {
      await tester.pumpWidget(harness(FakeVisitRepository()));
      await tester.pumpAndSettle();
      expect(find.text('Mes visites proposées'), findsNothing);
    });

    testWidgets('chaque visite a son créneau et un bouton Retirer', (
      tester,
    ) async {
      final repo = FakeVisitRepository()
        ..pending.addAll([
          _visit('a', DateTime(2026, 12, 10, 15), location: 'Chambre 12'),
          _visit('b', DateTime(2026, 12, 11, 9)),
        ]);
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(find.text('Mes visites proposées'), findsOneWidget);
      expect(find.text('jeudi 10 décembre à 15 h'), findsOneWidget);
      expect(find.text('Chambre 12, en attente de sa réponse'), findsOneWidget);
      expect(find.text('Retirer'), findsNWidgets(2));
    });

    testWidgets('Retirer demande confirmation, puis la visite part', (
      tester,
    ) async {
      final repo = FakeVisitRepository()
        ..pending.add(_visit('a', DateTime(2026, 12, 10, 15)));
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Retirer'));
      await tester.pumpAndSettle();
      expect(find.text('Retirer cette visite ?'), findsOneWidget);
      expect(repo.withdrawn, isEmpty);
      await tester.tap(find.text('Oui, retirer'));
      await tester.pumpAndSettle();

      expect(repo.withdrawn, ['a']);
      expect(find.text('Visite retirée.'), findsOneWidget);
      expect(find.text('Mes visites proposées'), findsNothing);
    });

    testWidgets('« Garder la visite » ne retire rien', (tester) async {
      final repo = FakeVisitRepository()
        ..pending.add(_visit('a', DateTime(2026, 12, 10, 15)));
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retirer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Garder la visite'));
      await tester.pumpAndSettle();
      expect(repo.withdrawn, isEmpty);
      expect(find.text('Mes visites proposées'), findsOneWidget);
    });

    testWidgets('changer reloadKey relit la liste', (tester) async {
      final repo = FakeVisitRepository();
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(find.text('Mes visites proposées'), findsNothing);
      repo.pending.add(_visit('a', DateTime(2026, 12, 10, 15)));
      await tester.pumpWidget(harness(repo, reloadKey: 1));
      await tester.pumpAndSettle();
      expect(find.text('Mes visites proposées'), findsOneWidget);
    });

    testWidgets('le bouton Retirer dit de quelle visite il s'agit', (tester) async {
      final repo = FakeVisitRepository()
        ..pending.add(_visit('a', DateTime(2026, 12, 10, 15)));
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Retirer la visite du jeudi 10 décembre à 15 h'),
        findsOneWidget,
      );
    });

    testWidgets('liste illisible : la phrase et Réessayer', (tester) async {
      final repo = FakeVisitRepository(
        failure: const AppError(
          AppErrorCode.unexpected,
          'Impossible de charger.',
        ),
      );
      await tester.pumpWidget(harness(repo));
      await tester.pumpAndSettle();
      expect(find.text('Impossible de charger.'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
    });
  });
}
