import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_auth/src/data/link_error.dart';
import 'package:vca_auth/src/domain/usecases/sign_in.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

// Un jeu de phrases où chaque champ a une valeur différente et reconnaissable :
// si un message sort sous la mauvaise forme ou du mauvais champ, le test le voit.
const _marked = AuthTexts(
  passwordRequired: 'T-passwordRequired',
  confirmEmailFirst: 'T-confirmEmailFirst',
  signInFailed: 'T-signInFailed',
  unexpectedError: 'T-unexpectedError',
  tooManyRequests: 'T-tooManyRequests',
  samePassword: 'T-samePassword',
  recoverySessionExpired: 'T-recoverySessionExpired',
  linkFailed: 'T-linkFailed',
  forgotPrompt: 'T-forgotPrompt',
  accountCreated: 'T-accountCreated',
);

/// Faux serveur : rend les réponses dans l'ordre. Une réponse `Exception` est levée.
class _FakeHttp extends http.BaseClient {
  _FakeHttp(this.responses);

  final List<(int, Object?)> responses;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().bytesToString();
    final (status, payload) = responses.removeAt(0);
    if (payload is Exception) throw payload;
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(payload))),
      status,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

/// Le flux de récupération (PKCE) garde une valeur le temps de la demande.
class _MemoryStorage extends GotrueAsyncStorage {
  final _items = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _items[key];

  @override
  Future<void> removeItem({required String key}) async => _items.remove(key);

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _items[key] = value;
}

const _session = {
  'access_token':
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEiLCJleHAiOjE5ODM4MTI5OTZ9.sig',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-1',
  'user': {
    'id': 'user-1',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'a@b.fr',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'created_at': '2026-12-05T00:00:00Z',
  },
};

Map<String, Object> _authError(int status, String code) => {
  'code': status,
  'error_code': code,
  'msg': 'message de Supabase, jamais montré',
};

/// Une composition réelle (repository Supabase) face à un faux serveur.
Future<AuthUseCases> _compose(
  List<(int, Object?)> responses, {
  AuthTexts? texts,
  bool signedIn = false,
}) async {
  final client = SupabaseClient(
    'https://example.test',
    'cle-publishable-de-test',
    httpClient: _FakeHttp([if (signedIn) (200, _session), ...responses]),
    authOptions: AuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: _MemoryStorage(),
    ),
  );
  addTearDown(client.dispose);
  if (signedIn) {
    await client.auth.signInWithPassword(email: 'a@b.fr', password: 'secret');
  }
  return texts == null
      ? composeAuth(client)
      : composeAuth(client, texts: texts);
}

class _SignedOutRepository implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Future<Result<Profile>> signIn({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<Result<Profile?>> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async => const Result.ok(null);

  @override
  Future<Result<void>> signOut() => throw UnimplementedError();

  @override
  Future<Result<void>> requestPasswordReset(String email) async =>
      const Result.ok(null);

  @override
  Future<Result<void>> updatePassword(String newPassword) =>
      throw UnimplementedError();

  @override
  Stream<void> get passwordRecoveryStarted => const Stream<void>.empty();
}

String _message<T>(Result<T> result) => result.when(
  ok: (_) => fail('une erreur était attendue'),
  err: (e) => e.message,
);

/// Un cas : l'action qui échoue, ce que le serveur répond, et le texte attendu
/// au tutoiement puis dans le jeu `_marked`.
typedef _Case = ({
  String name,
  bool signedIn,
  List<(int, Object?)> responses,
  Future<Result<Object?>> Function(AuthUseCases) run,
  String tutoiement,
  String marked,
});

final _cases = <_Case>[
  (
    name: 'adresse non confirmée',
    signedIn: false,
    responses: [(400, _authError(400, 'email_not_confirmed'))],
    run: (u) => u.signIn(email: 'a@b.fr', password: 'secret'),
    tutoiement: 'Confirme ton adresse e-mail avant de te connecter.',
    marked: 'T-confirmEmailFirst',
  ),
  (
    name: 'connexion refusée sans cause connue',
    signedIn: false,
    responses: [(400, _authError(400, 'une_cause_inconnue'))],
    run: (u) => u.signIn(email: 'a@b.fr', password: 'secret'),
    tutoiement: 'Connexion impossible, réessaie.',
    marked: 'T-signInFailed',
  ),
  (
    name: 'panne en lisant le profil',
    signedIn: false,
    responses: [
      (200, _session),
      (500, {'code': 'XX000', 'message': 'panne'}),
    ],
    run: (u) => u.signIn(email: 'a@b.fr', password: 'secret'),
    tutoiement: 'Une erreur est survenue, réessaie.',
    marked: 'T-unexpectedError',
  ),
  (
    name: 'trop de demandes de récupération',
    signedIn: false,
    responses: [(429, _authError(429, 'over_email_send_rate_limit'))],
    run: (u) => u.requestPasswordReset('a@b.fr'),
    tutoiement:
        'Trop de demandes. Patiente quelques minutes avant de réessayer.',
    marked: 'T-tooManyRequests',
  ),
  (
    name: 'nouveau mot de passe identique',
    signedIn: true,
    responses: [(422, _authError(422, 'same_password'))],
    run: (u) => u.updatePassword(
      password: 'nouveau-secret',
      confirmation: 'nouveau-secret',
    ),
    tutoiement: "Choisis un mot de passe différent de l'ancien.",
    marked: 'T-samePassword',
  ),
  (
    name: 'session de récupération disparue',
    signedIn: true,
    responses: [(401, _authError(401, 'session_expired'))],
    run: (u) => u.updatePassword(
      password: 'nouveau-secret',
      confirmation: 'nouveau-secret',
    ),
    tutoiement: 'Le lien a expiré. Redemande un e-mail de récupération.',
    marked: 'T-recoverySessionExpired',
  ),
];

void main() {
  group('AuthTexts.tutoiement, le jeu par défaut', () {
    test('garde les phrases exactes que lit un aidant', () {
      const t = AuthTexts.tutoiement;
      expect(t.passwordRequired, 'Saisis ton mot de passe.');
      expect(
        t.confirmEmailFirst,
        'Confirme ton adresse e-mail avant de te connecter.',
      );
      expect(t.signInFailed, 'Connexion impossible, réessaie.');
      expect(t.unexpectedError, 'Une erreur est survenue, réessaie.');
      expect(
        t.tooManyRequests,
        'Trop de demandes. Patiente quelques minutes avant de réessayer.',
      );
      expect(t.samePassword, "Choisis un mot de passe différent de l'ancien.");
      expect(
        t.recoverySessionExpired,
        'Le lien a expiré. Redemande un e-mail de récupération.',
      );
      expect(
        t.linkFailed,
        'Ce lien a expiré ou a déjà servi. '
        'Redemande-en un avec « Mot de passe oublié ? ».',
      );
      expect(
        t.forgotPrompt,
        'Saisis ton adresse e-mail. Tu recevras un lien pour choisir '
        'un nouveau mot de passe.',
      );
      expect(
        t.accountCreated,
        'Compte créé. Confirme ton adresse e-mail pour te connecter.',
      );
    });
  });

  group('les messages du repository Supabase', () {
    for (final c in _cases) {
      test('${c.name} : tutoiement par défaut', () async {
        final useCases = await _compose(c.responses, signedIn: c.signedIn);
        expect(_message(await c.run(useCases)), c.tutoiement);
      });

      test('${c.name} : suit le jeu de phrases fourni', () async {
        final useCases = await _compose(
          c.responses,
          texts: _marked,
          signedIn: c.signedIn,
        );
        expect(_message(await c.run(useCases)), c.marked);
      });
    }

    test('le code d\'erreur ne change pas avec le jeu de phrases', () async {
      final useCases = await _compose([
        (400, _authError(400, 'email_not_confirmed')),
      ], texts: _marked);
      final res = await useCases.signIn(email: 'a@b.fr', password: 'secret');
      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.unauthenticated,
      );
    });
  });

  group('le use case de connexion', () {
    test('mot de passe vide : tutoiement par défaut', () async {
      final signIn = makeSignIn(repository: _SignedOutRepository());
      expect(
        _message(await signIn(email: 'a@b.fr', password: '')),
        'Saisis ton mot de passe.',
      );
    });

    test('mot de passe vide : suit le jeu de phrases fourni', () async {
      final signIn = makeSignIn(
        repository: _SignedOutRepository(),
        texts: _marked,
      );
      expect(
        _message(await signIn(email: 'a@b.fr', password: '')),
        'T-passwordRequired',
      );
    });
  });

  group('le lien d\'e-mail en échec', () {
    const expired = AuthException(
      'Email link is invalid or has expired',
      statusCode: 'otp_expired',
      code: 'access_denied',
    );

    test('suit le jeu de phrases fourni', () {
      expect(
        appErrorFromLinkFailure(expired, texts: _marked)?.message,
        'T-linkFailed',
      );
    });
  });

  group('le contrôleur et les écrans', () {
    test('lisent le jeu de phrases de la composition', () {
      final controller = AuthController(
        AuthUseCases.fromRepository(_SignedOutRepository(), texts: _marked),
      );
      expect(controller.texts, same(_marked));
      expect(
        AuthController(
          AuthUseCases.fromRepository(_SignedOutRepository()),
        ).texts,
        same(AuthTexts.tutoiement),
      );
    });

    test(
      'l\'inscription à confirmer par e-mail suit le jeu de phrases',
      () async {
        Future<String?> infoAfterSignUp(AuthTexts? texts) async {
          final useCases = texts == null
              ? AuthUseCases.fromRepository(_SignedOutRepository())
              : AuthUseCases.fromRepository(
                  _SignedOutRepository(),
                  texts: texts,
                );
          final controller = AuthController(useCases);
          await controller.init();
          await controller.signUp('a@b.fr', 'secret-123', 'Léa');
          return controller.info;
        }

        expect(
          await infoAfterSignUp(null),
          'Compte créé. Confirme ton adresse e-mail pour te connecter.',
        );
        expect(await infoAfterSignUp(_marked), 'T-accountCreated');
      },
    );

    Future<void> openForgotMode(WidgetTester tester, AuthTexts? texts) async {
      final repository = _SignedOutRepository();
      final controller = AuthController(
        texts == null
            ? AuthUseCases.fromRepository(repository)
            : AuthUseCases.fromRepository(repository, texts: texts),
      );
      await controller.init();
      await tester.pumpWidget(
        MaterialApp(home: AuthGate(controller: controller)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mot de passe oublié ?'));
      await tester.pumpAndSettle();
    }

    testWidgets('« Mot de passe oublié » explique au tutoiement par défaut', (
      tester,
    ) async {
      await openForgotMode(tester, null);
      expect(
        find.text(
          'Saisis ton adresse e-mail. Tu recevras un lien pour choisir '
          'un nouveau mot de passe.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('« Mot de passe oublié » suit le jeu de phrases fourni', (
      tester,
    ) async {
      await openForgotMode(tester, _marked);
      expect(find.text('T-forgotPrompt'), findsOneWidget);
    });
  });
}
