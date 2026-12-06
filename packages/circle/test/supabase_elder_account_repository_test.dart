import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_circle/src/data/repositories/supabase_elder_account_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux serveur : rend la réponse voulue, avec ses en-têtes, sans réseau.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.status, this.payload, {this.relayError = false});

  final int status;
  final Object? payload;
  final bool relayError;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async => http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(payload))),
        status,
        request: request,
        headers: {'content-type': 'application/json', if (relayError) 'x-relay-error': 'true'},
      );
}

Future<Result<String>> _create(_FakeHttp server) async {
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: server,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return SupabaseElderAccountRepository(client)
      .createElderAccount(careRecipientId: 'proche-1', email: 'simone@exemple.fr', password: 'secret12');
}

AppError _error(Result<String> res) => res.when(ok: (v) => fail('succès inattendu : $v'), err: (e) => e);

void main() {
  test('une réponse de la fonction (FunctionsHttpException) garde son message', () async {
    final error = _error(await _create(_FakeHttp(409, {'message': 'Cet e-mail est déjà pris.'})));
    expect((error.code, error.message), (AppErrorCode.conflict, 'Cet e-mail est déjà pris.'));
  });

  test("une erreur du relais (FunctionsRelayException) n'a pas son message repris : la phrase par défaut", () async {
    final error = _error(await _create(_FakeHttp(401, {'message': 'Invalid JWT'}, relayError: true)));
    expect((error.code, error.message), (AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'));
  });

  test('une erreur du relais hors contrat donne la phrase générique', () async {
    final error = _error(await _create(_FakeHttp(404, {'message': 'Requested function was not found'}, relayError: true)));
    expect((error.code, error.message), (AppErrorCode.unexpected, "Le compte Aîné n'a pas pu être créé. Réessaie."));
  });

  test('201 avec account_id : retourne le compte', () async {
    final res = await _create(_FakeHttp(201, {'account_id': 'compte-1'}));
    expect(res.when(ok: (id) => id, err: (e) => fail(e.message)), 'compte-1');
  });
}
