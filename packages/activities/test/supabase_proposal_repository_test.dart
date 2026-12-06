import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final List<http.BaseRequest> capturedRequests = [];
  final List<String> capturedBodies = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    capturedRequests.add(request);
    final bodyString = await request.finalize().bytesToString();
    capturedBodies.add(bodyString);
    final (status, body) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

const _sessionPayload = {
  'access_token':
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJleHAiOjE5ODM4MTI5OTZ9.sig',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-1',
  'user': {
    'id': 'user-1',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'aine@example.test',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-12-05T00:00:00Z',
  },
};

Map<String, Object?> _proposalRow({
  String id = 'reg-1',
  String status = 'proposee',
  String title = 'Atelier poterie',
  String startsAt = '2026-12-10T14:00:00+00:00',
  String endsAt = '2026-12-10T16:00:00+00:00',
  String location = 'Salle des fêtes',
  String? type,
}) => {
  'id': id,
  'status': status,
  'care_recipient_id': 'cr-1',
  'created_at': '2026-12-05T10:00:00+00:00',
  'activities': {
    'title': title,
    'starts_at': startsAt,
    'ends_at': endsAt,
    'location': location,
    'type': ?type,
  },
};

void main() {
  Future<(SupabaseClient, _FakeHttp)> signedInClient(
    List<(int, Object?)> responses,
  ) async {
    final httpClient = _FakeHttp([(200, _sessionPayload), ...responses]);
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: httpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
    return (client, httpClient);
  }

  test('sans session : AppErrorCode.unauthenticated', () async {
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: _FakeHttp([]),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);

    final proposalUseCases = composeProposal(client);

    final resPending = await proposalUseCases.loadProposal(
      careRecipientId: 'cr-1',
    );
    expect(
      resPending.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final resAnswer = await proposalUseCases.answerProposal(
      registrationId: 'reg-1',
      accepted: true,
    );
    expect(
      resAnswer.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test(
    'pendingProposal : aucune ligne -> Result.ok(null) ; une ligne -> champs mappés',
    () async {
      final (clientNone, _) = await signedInClient([(200, <Object?>[])]);
      final resNone = await composeProposal(
        clientNone,
      ).loadProposal(careRecipientId: 'cr-1');
      expect(resNone.isOk, isTrue);
      expect(resNone.when(ok: (p) => p, err: (_) => 'error'), isNull);

      final (clientOne, _) = await signedInClient([
        (
          200,
          [
            _proposalRow(
              id: 'reg-42',
              status: 'proposee',
              title: 'Atelier peinture',
              startsAt: '2026-12-10T14:00:00+00:00',
              endsAt: '2026-12-10T16:00:00+00:00',
              location: 'Centre culturel',
            ),
          ],
        ),
      ]);
      final resOne = await composeProposal(
        clientOne,
      ).loadProposal(careRecipientId: 'cr-1');
      expect(resOne.isOk, isTrue);
      final proposal = resOne.when(ok: (p) => p, err: (_) => null);
      expect(proposal, isNotNull);
      expect(proposal!.registrationId, 'reg-42');
      expect(proposal.activityTitle, 'Atelier peinture');
      expect(proposal.location, 'Centre culturel');
      expect(proposal.status, RegistrationStatus.proposee);
      expect(proposal.isPending, isTrue);
      expect(
        proposal.startsAt,
        DateTime.parse('2026-12-10T14:00:00+00:00').toLocal(),
      );
      expect(
        proposal.endsAt,
        DateTime.parse('2026-12-10T16:00:00+00:00').toLocal(),
      );
    },
  );

  test(
    "pendingProposal : rend l'activité qui commence le plus tôt, parmi des "
    'propositions reçues dans le désordre',
    () async {
      final (client, _) = await signedInClient([
        (
          200,
          [
            _proposalRow(
              id: 'reg-tard',
              title: 'Atelier tardif',
              startsAt: '2026-12-20T14:00:00+00:00',
              endsAt: '2026-12-20T16:00:00+00:00',
            ),
            _proposalRow(
              id: 'reg-tot',
              title: 'Atelier proche',
              startsAt: '2026-12-08T14:00:00+00:00',
              endsAt: '2026-12-08T16:00:00+00:00',
            ),
            _proposalRow(
              id: 'reg-milieu',
              title: 'Atelier du milieu',
              startsAt: '2026-12-12T14:00:00+00:00',
              endsAt: '2026-12-12T16:00:00+00:00',
            ),
          ],
        ),
      ]);

      final res = await composeProposal(
        client,
      ).loadProposal(careRecipientId: 'cr-1');

      expect(
        res.when(ok: (p) => p?.registrationId, err: (_) => 'erreur'),
        'reg-tot',
      );
    },
  );

  test(
    "pendingProposal : n'interroge que les activités à venir et non annulées",
    () async {
      final (client, fakeHttp) = await signedInClient([(200, <Object?>[])]);

      await composeProposal(client).loadProposal(careRecipientId: 'cr-1');

      final get = fakeHttp.capturedRequests.lastWhere(
        (request) => request.method == 'GET',
      );
      final query = get.url.queryParameters;
      // !inner : une inscription dont l'activité est exclue disparaît, au
      // lieu de revenir avec une activité vide.
      expect(query['select'], contains('activities!inner('));
      expect(query['activities.cancelled_at'], 'is.null');
      expect(query['activities.ends_at'], startsWith('gte.'));
      expect(query['status'], 'eq.proposee');
    },
  );

  test(
    'answerProposal accepté : requête d\'update {"status":"acceptee"} et état acceptee',
    () async {
      final (client, fakeHttp) = await signedInClient([
        (
          200,
          [
            _proposalRow(
              id: 'reg-1',
              status: 'acceptee',
              title: 'Atelier poterie',
            ),
          ],
        ),
      ]);

      final res = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-1', accepted: true);

      expect(res.isOk, isTrue);
      final proposal = res.when(ok: (p) => p, err: (_) => null);
      expect(proposal?.status, RegistrationStatus.acceptee);

      final updateBody = fakeHttp.capturedBodies.firstWhere(
        (body) => body.contains('"status":"acceptee"'),
        orElse: () => '',
      );
      expect(updateBody, isNotEmpty);

      // Le filtre protège une réponse déjà donnée : sans lui, l'update
      // écraserait un statut acceptee ou refusee.
      final patch = fakeHttp.capturedRequests.lastWhere(
        (request) => request.method == 'PATCH',
      );
      expect(patch.url.queryParameters['status'], 'eq.proposee');
    },
  );

  test(
    'answerProposal refusé : corps {"status":"refusee"} et état refusee',
    () async {
      final (client, fakeHttp) = await signedInClient([
        (200, [_proposalRow(id: 'reg-1', status: 'refusee')]),
      ]);

      final res = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-1', accepted: false);

      expect(res.isOk, isTrue);
      expect(
        res.when(ok: (p) => p.status, err: (_) => null),
        RegistrationStatus.refusee,
      );
      final updateBody = fakeHttp.capturedBodies.firstWhere(
        (body) => body.contains('"status":"refusee"'),
        orElse: () => '',
      );
      expect(updateBody, isNotEmpty);
    },
  );

  test(
    'déjà répondu : update sans ligne puis relecture -> rend l\'état courant, pas d\'erreur',
    () async {
      final (client, _) = await signedInClient([
        (200, <Object?>[]),
        (
          200,
          _proposalRow(
            id: 'reg-1',
            status: 'refusee',
            title: 'Atelier poterie',
          ),
        ),
      ]);

      final res = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-1', accepted: true);

      expect(res.isOk, isTrue);
      final proposal = res.when(ok: (p) => p, err: (_) => null);
      expect(proposal?.status, RegistrationStatus.refusee);
    },
  );

  test(
    'proposition disparue : update sans ligne et relecture vide -> AppErrorCode.notFound',
    () async {
      final (client, _) = await signedInClient([
        (200, <Object?>[]),
        (200, null),
      ]);

      final res = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-1', accepted: true);

      expect(res.isOk, isFalse);
      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.notFound,
      );
      expect(
        res.when(ok: (_) => null, err: (e) => e.message),
        "Cette proposition n'existe plus.",
      );
    },
  );

  test(
    'pendingProposal : une activité de type visite est reconnue, pas une animation',
    () async {
      final (client, fakeHttp) = await signedInClient([
        (200, [_proposalRow(id: 'reg-v', title: 'Visite de Marie', type: 'visite')]),
        (200, [_proposalRow(id: 'reg-a', type: 'atelier')]),
      ]);

      final visit = await composeProposal(
        client,
      ).loadProposal(careRecipientId: 'cr-1');
      final other = await composeProposal(
        client,
      ).loadProposal(careRecipientId: 'cr-1');

      expect(visit.when(ok: (p) => p?.isVisit, err: (_) => null), isTrue);
      expect(other.when(ok: (p) => p?.isVisit, err: (_) => null), isFalse);
      final get = fakeHttp.capturedRequests.firstWhere(
        (request) => request.method == 'GET',
      );
      expect(get.url.queryParameters['select'], contains('type'));
    },
  );

  test(
    'answerProposal : une visite répondue reste reconnue (update, puis relecture)',
    () async {
      final (client, fakeHttp) = await signedInClient([
        (
          200,
          [_proposalRow(id: 'reg-v', status: 'acceptee', title: 'Visite de Marie', type: 'visite')],
        ),
        (200, <Object?>[]),
        (
          200,
          _proposalRow(id: 'reg-v', status: 'refusee', title: 'Visite de Marie', type: 'visite'),
        ),
      ]);

      final updated = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-v', accepted: true);
      final reread = await composeProposal(
        client,
      ).answerProposal(registrationId: 'reg-v', accepted: true);

      expect(updated.when(ok: (p) => p.isVisit, err: (_) => null), isTrue);
      expect(reread.when(ok: (p) => p.isVisit, err: (_) => null), isTrue);
      for (final request in fakeHttp.capturedRequests.where(
        (r) => r.url.path.endsWith('/registrations'),
      )) {
        expect(request.url.queryParameters['select'], contains('type'));
      }
    },
  );
}
