import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_dictation/src/data/repositories/supabase_stt_token_provider.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('sttTokenFromResponse valide le jeton renvoyé', () {
    expect(
      sttTokenFromResponse({'token': '  abc.def.ghi  '})
          .when(ok: (t) => t, err: (_) => null),
      'abc.def.ghi',
    );
    for (final invalid in [
      null,
      'pas-une-map',
      <String, dynamic>{},
      {'token': ''},
      {'token': '   '},
      {'token': 123},
    ]) {
      expect(
        sttTokenFromResponse(invalid)
            .when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.unexpected,
      );
    }
  });

  test('SupabaseSttTokenProvider demande scope stt et gère les erreurs',
      () async {
    late String calledName;
    late Map<String, dynamic> calledBody;
    final okProvider = SupabaseSttTokenProvider.custom((name, body) async {
      calledName = name;
      calledBody = body;
      return {'token': 'jwt-stt'};
    });

    final okRes = await okProvider.fetchToken();
    expect(calledName, 'media-token');
    expect(calledBody, {'scope': 'stt'});
    expect(okRes.when(ok: (t) => t, err: (_) => null), 'jwt-stt');

    final unauthProvider = SupabaseSttTokenProvider.custom((_, _) async {
      throw const FunctionException(status: 401);
    });
    expect(
      (await unauthProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final serverErrProvider = SupabaseSttTokenProvider.custom((_, _) async {
      throw const FunctionException(status: 500);
    });
    expect(
      (await serverErrProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final unexpectedErrProvider =
        SupabaseSttTokenProvider.custom((_, _) async {
      throw StateError('boom');
    });
    expect(
      (await unexpectedErrProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );
  });
}
