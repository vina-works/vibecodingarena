import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/src/data/repositories/supabase_subscription_repository.dart';

/// Faux serveur : rend les réponses dans l'ordre et garde les requêtes reçues.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;
  final requests = <(String method, Uri url, String body)>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().bytesToString();
    requests.add((request.method, request.url, body));
    final (status, payload) = responses.removeAt(0);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(payload))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

(SupabaseSubscriptionRepository, _FakeHttp) _repository(List<(int, Object?)> responses) {
  final server = _FakeHttp(responses);
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: server,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return (SupabaseSubscriptionRepository(client), server);
}

AppError _error<T>(Result<T> r) => r.when(ok: (_) => fail('Une erreur était attendue'), err: (e) => e);

void main() {
  group('subscriptionOf', () {
    test("lit l'abonnement de la personne aidée, sans colonne Stripe", () async {
      final (repository, server) = _repository([
        (200, {'care_recipient_id': 'proche-1', 'status': 'active', 'trial_ends_at': '2026-12-20T10:00:00+00:00'}),
      ]);

      final result = await repository.subscriptionOf('proche-1');

      expect(result.when(ok: (s) => s.status, err: (_) => null), 'active');
      final (method, url, _) = server.requests.single;
      expect(method, 'GET');
      expect(url.path, '/rest/v1/subscriptions');
      expect(url.queryParameters['care_recipient_id'], 'eq.proche-1');
      // Les colonnes Stripe ne sont pas lisibles par l'API : les demander ferait échouer la requête.
      expect(url.queryParameters['select'], isNot(contains('stripe')));
    });

    test("sans ligne, répond que l'abonnement est introuvable", () async {
      final (repository, _) = _repository([(200, <Object?>[])]);
      expect(_error(await repository.subscriptionOf('proche-1')).code, AppErrorCode.notFound);
    });

    test("une panne de la base devient une phrase, sans le message technique", () async {
      final (repository, _) = _repository([
        (500, {'code': 'XX000', 'message': 'connection refused'}),
      ]);
      final e = _error(await repository.subscriptionOf('proche-1'));
      expect(e.code, AppErrorCode.unexpected);
      expect(e.message, isNot(contains('refused')));
    });
  });

  group('pages Stripe', () {
    test('appelle create-checkout-session avec la personne aidée', () async {
      final (repository, server) = _repository([
        (200, {'url': 'https://checkout.stripe.com/c/pay/cs_1'}),
      ]);

      final result = await repository.checkoutUrl('proche-1');

      expect(result.when(ok: (u) => u.host, err: (_) => null), 'checkout.stripe.com');
      final (method, url, body) = server.requests.single;
      expect((method, url.path), ('POST', '/functions/v1/create-checkout-session'));
      expect(jsonDecode(body), {'care_recipient_id': 'proche-1'});
    });

    test('appelle create-billing-portal avec la personne aidée', () async {
      final (repository, server) = _repository([
        (200, {'url': 'https://billing.stripe.com/p/session/x'}),
      ]);

      final result = await repository.billingPortalUrl('proche-1');

      expect(result.isOk, isTrue);
      final (_, url, body) = server.requests.single;
      expect(url.path, '/functions/v1/create-billing-portal');
      expect(jsonDecode(body), {'care_recipient_id': 'proche-1'});
    });

    test('le nom de la fonction est injecté, sans dépendre du code des fonctions', () async {
      final server = _FakeHttp([
        (200, {'url': 'https://checkout.stripe.com/c/pay/cs_1'}),
      ]);
      final client = SupabaseClient('https://example.test', 'cle', httpClient: server);
      addTearDown(client.dispose);

      await SupabaseSubscriptionRepository(client, checkoutFunction: 'autre-nom').checkoutUrl('proche-1');

      expect(server.requests.single.$2.path, '/functions/v1/autre-nom');
    });

    test("la phrase d'une erreur 403 de la fonction arrive à l'écran", () async {
      final (repository, _) = _repository([
        (403, {'error': "Seul l'aidant principal peut s'abonner."}),
      ]);

      final e = _error(await repository.checkoutUrl('proche-1'));

      expect((e.code, e.message), (AppErrorCode.forbidden, "Seul l'aidant principal peut s'abonner."));
    });

    test('une panne réseau devient une phrase inattendue', () async {
      final server = _FakeHttp([]); // removeAt sur une liste vide lève une exception.
      final client = SupabaseClient('https://example.test', 'cle', httpClient: server);
      addTearDown(client.dispose);

      final e = _error(await SupabaseSubscriptionRepository(client).checkoutUrl('proche-1'));

      expect(e.code, AppErrorCode.unexpected);
    });
  });
}
