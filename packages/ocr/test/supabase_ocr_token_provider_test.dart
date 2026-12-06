import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_ocr/src/data/repositories/supabase_ocr_token_provider.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('ocrTokenFromResponse valide le jeton renvoyé', () {
    expect(
      ocrTokenFromResponse({'token': '  abc.def.ghi  '})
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
        ocrTokenFromResponse(invalid)
            .when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.unexpected,
      );
    }
  });

  test('SupabaseOcrTokenProvider demande scope ocr et gère les erreurs',
      () async {
    late String calledName;
    late Map<String, dynamic> calledBody;
    final okProvider = SupabaseOcrTokenProvider.custom((name, body) async {
      calledName = name;
      calledBody = body;
      return {'token': 'jwt-ocr'};
    });

    final okRes = await okProvider.fetchToken();
    expect(calledName, 'media-token');
    expect(calledBody, {'scope': 'ocr'});
    expect(okRes.when(ok: (t) => t, err: (_) => null), 'jwt-ocr');

    final unauthProvider = SupabaseOcrTokenProvider.custom((_, _) async {
      throw const FunctionException(status: 401);
    });
    expect(
      (await unauthProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );

    final serverErrProvider = SupabaseOcrTokenProvider.custom((_, _) async {
      throw const FunctionException(status: 500);
    });
    expect(
      (await serverErrProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final unexpectedErrProvider =
        SupabaseOcrTokenProvider.custom((_, _) async {
      throw StateError('boom');
    });
    expect(
      (await unexpectedErrProvider.fetchToken())
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );
  });

  test('composeOcr câble HttpOcrRepository avec le tokenProvider', () async {
    late String? authHeader;
    final client = MockClient((req) async {
      authHeader = req.headers['Authorization'];
      return http.Response('{"text": "Texte extrait"}', 200);
    });
    final supabase = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final ocr = composeOcr(
      baseUrl: 'https://api.sunshyne.cc',
      supabaseClient: supabase,
      tokenProvider: () async => const Result.ok('jeton-test'),
      client: client,
    );
    final res = await ocr.extractText(
      const OcrImageInput(
        bytes: [137, 80, 78, 71],
        fileName: 'a.png',
        contentType: 'image/png',
      ),
    );
    expect(authHeader, 'Bearer jeton-test');
    expect(res.when(ok: (r) => r.text, err: (_) => null), 'Texte extrait');
  });
}
