import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_recap/src/data/repositories/supabase_recap_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux serveur HTTP pour tester le mapping d'erreurs Supabase sans réseau.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().toBytes();
    final (status, payload) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(payload))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

SupabaseRecapRepository _repository(List<(int, Object?)> responses) {
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: _FakeHttp(responses),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return SupabaseRecapRepository(client);
}

AppError _error<T>(Result<T> r) =>
    r.when(ok: (_) => fail('Une erreur était attendue'), err: (e) => e);

void main() {
  group('generateMonthlyRecap', () {
    test('retourne le Carnet du mois quand la fonction répond 200', () async {
      final repo = _repository([
        (
          200,
          {
            'recap': {
              'id': 'rec-1',
              'care_recipient_id': 'cr-1',
              'period_month': '2026-11',
              'storage_path': 'cr-1/2026-11.pdf',
              'title': 'Carnet du mois de novembre 2026',
              'summary_stats': {
                'activities_count': 2,
                'attended_count': 1,
                'photos_count': 0,
                'journal_entries_count': 1,
                'tasks_done_count': 3,
                'tasks_total_count': 4,
                'circle_members_count': 2,
                'top_themes': ['Musique'],
              },
              'generated_at': '2026-12-01T06:00:00Z',
            },
          },
        ),
      ]);

      final res = await repo.generateMonthlyRecap(
        careRecipientId: 'cr-1',
        periodMonth: '2026-11',
      );

      expect(res.isOk, isTrue);
      expect(res.when(ok: (r) => r.id, err: (_) => null), 'rec-1');
    });

    test('401 renvoie AppErrorCode.unauthenticated sans fuite brute', () async {
      final repo = _repository([
        (
          401,
          {
            'message': 'Invalid JWT: stack trace at verifyJwt.ts:12',
          },
        ),
      ]);

      final err = _error(
        await repo.generateMonthlyRecap(
          careRecipientId: 'cr-1',
          periodMonth: '2026-11',
        ),
      );

      expect(err.code, AppErrorCode.unauthenticated);
      expect(err.message, isNot(contains('JWT')));
      expect(err.message, isNot(contains('stack trace')));
    });

    test('403 renvoie AppErrorCode.forbidden sans exposer de message brut', () async {
      final repo = _repository([
        (
          403,
          {
            'error': 'subscription_inactive',
            'message': 'Forbidden: RLS policy failed at index.ts:88',
          },
        ),
      ]);

      final err = _error(
        await repo.generateMonthlyRecap(
          careRecipientId: 'cr-1',
          periodMonth: '2026-11',
        ),
      );

      expect(err.code, AppErrorCode.forbidden);
      expect(err.message, isNot(contains('RLS')));
      expect(err.message, isNot(contains('index.ts')));
    });

    test('404 renvoie AppErrorCode.notFound sans exposer de trace', () async {
      final repo = _repository([
        (
          404,
          {
            'message': 'care_recipient not found in public.care_recipients',
          },
        ),
      ]);

      final err = _error(
        await repo.generateMonthlyRecap(
          careRecipientId: 'cr-1',
          periodMonth: '2026-11',
        ),
      );

      expect(err.code, AppErrorCode.notFound);
      expect(err.message, isNot(contains('public.care_recipients')));
    });

    test('400 renvoie AppErrorCode.validation', () async {
      final repo = _repository([
        (400, {'message': 'Période invalide.'}),
      ]);

      final err = _error(
        await repo.generateMonthlyRecap(
          careRecipientId: 'cr-1',
          periodMonth: '2026-11',
        ),
      );

      expect(err.code, AppErrorCode.validation);
      expect(err.message, 'Période invalide.');
    });

    test('500 renvoie AppErrorCode.unexpected sans exposer de trace technique', () async {
      final repo = _repository([
        (
          500,
          {
            'message': 'TypeError: Cannot read properties of undefined at pdf.ts:42',
          },
        ),
      ]);

      final err = _error(
        await repo.generateMonthlyRecap(
          careRecipientId: 'cr-1',
          periodMonth: '2026-11',
        ),
      );

      expect(err.code, AppErrorCode.unexpected);
      expect(err.message, isNot(contains('TypeError')));
      expect(err.message, isNot(contains('pdf.ts')));
    });
  });

  group('getRecapDownloadUrl', () {
    test('401, 403, 404 et 500 du stockage sont mappés sans fuite', () async {
      final repo = _repository([
        (401, {'statusCode': '401', 'error': 'Unauthorized', 'message': 'jwt expired'}),
        (403, {'statusCode': '403', 'error': 'Forbidden', 'message': 'storage RLS denied'}),
        (404, {'statusCode': '404', 'error': 'Not Found', 'message': 'object not found'}),
        (500, {'statusCode': '500', 'error': 'Internal', 'message': 'disk full'}),
      ]);

      final err401 = _error(await repo.getRecapDownloadUrl(storagePath: 'cr-1/2026-11.pdf'));
      expect(err401.code, AppErrorCode.unauthenticated);
      expect(err401.message, isNot(contains('jwt')));

      final err403 = _error(await repo.getRecapDownloadUrl(storagePath: 'cr-1/2026-11.pdf'));
      expect(err403.code, AppErrorCode.forbidden);
      expect(err403.message, isNot(contains('RLS')));

      final err404 = _error(await repo.getRecapDownloadUrl(storagePath: 'cr-1/2026-11.pdf'));
      expect(err404.code, AppErrorCode.notFound);
      expect(err404.message, isNot(contains('object')));

      final err500 = _error(await repo.getRecapDownloadUrl(storagePath: 'cr-1/2026-11.pdf'));
      expect(err500.code, AppErrorCode.unexpected);
      expect(err500.message, isNot(contains('disk full')));
    });
  });

  group('listEhpadResidents & listMonthlyRecaps', () {
    test('42501 renvoie AppErrorCode.forbidden et 500 renvoie unexpected', () async {
      final repo = _repository([
        (403, {'code': '42501', 'message': 'permission denied for table care_recipients'}),
        (500, {'code': 'XX000', 'message': 'connection refused'}),
        (403, {'code': '42501', 'message': 'permission denied for table monthly_recaps'}),
        (500, {'code': 'XX000', 'message': 'connection refused'}),
      ]);

      final resErr403 = _error(await repo.listEhpadResidents(ehpadId: 'ehpad-1'));
      expect(resErr403.code, AppErrorCode.forbidden);
      expect(resErr403.message, isNot(contains('care_recipients')));

      final resErr500 = _error(await repo.listEhpadResidents(ehpadId: 'ehpad-1'));
      expect(resErr500.code, AppErrorCode.unexpected);
      expect(resErr500.message, isNot(contains('refused')));

      final recapErr403 = _error(await repo.listMonthlyRecaps(careRecipientId: 'cr-1'));
      expect(recapErr403.code, AppErrorCode.forbidden);
      expect(recapErr403.message, isNot(contains('monthly_recaps')));

      final recapErr500 = _error(await repo.listMonthlyRecaps(careRecipientId: 'cr-1'));
      expect(recapErr500.code, AppErrorCode.unexpected);
      expect(recapErr500.message, isNot(contains('refused')));
    });
  });
}
