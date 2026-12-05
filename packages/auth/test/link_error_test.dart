import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_auth/src/data/link_error.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  group('appErrorFromLinkFailure', () {
    test('un lien expiré donne un message clair', () {
      final error = appErrorFromLinkFailure(
        const AuthException(
          'Email link is invalid or has expired',
          statusCode: 'otp_expired',
          code: 'access_denied',
        ),
      );
      expect(error?.code, AppErrorCode.unauthenticated);
      expect(
        error?.message,
        'Ce lien a expiré ou a déjà servi. '
        'Redemande-en un avec « Mot de passe oublié ? ».',
      );
    });

    test('un lien refusé sans code précis donne le même message', () {
      final error = appErrorFromLinkFailure(
        const AuthException('Access denied', code: 'access_denied'),
      );
      expect(error, isNotNull);
    });

    test('un échec de session sans rapport avec un lien est ignoré', () {
      final error = appErrorFromLinkFailure(
        const AuthException(
          'Invalid Refresh Token',
          statusCode: '400',
          code: 'refresh_token_not_found',
        ),
      );
      expect(error, isNull);
    });

    test('une erreur qui n est pas une AuthException est ignorée', () {
      expect(appErrorFromLinkFailure(StateError('boom')), isNull);
    });
  });
}
