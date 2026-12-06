import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vca_ocr/src/data/repositories/http_ocr_repository.dart';
import 'package:vca_ocr/src/domain/entities/ocr_document.dart';
import 'package:vca_shared/vca_shared.dart';

const _sampleInput = OcrImageInput(
  bytes: [137, 80, 78, 71],
  fileName: 'affiche.png',
  contentType: 'image/png',
);

Future<Result<String>> _okToken() async => const Result.ok('jeton-court-terme');

void main() {
  test('envoie POST /ocr en multipart avec Bearer et sans X-API-Key',
      () async {
    late String method;
    late Uri url;
    late String? authorization;
    late String? apiKey;
    late String? contentType;

    final client = MockClient((request) async {
      method = request.method;
      url = request.url;
      authorization = request.headers['Authorization'];
      apiKey = request.headers['X-API-Key'];
      contentType = request.headers['content-type'];
      return http.Response(
        jsonEncode({'text': '  Thé dansant dimanche 15h  '}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final repo = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc/',
      getToken: _okToken,
      client: client,
    );

    final res = await repo.extractText(_sampleInput);
    expect(method, 'POST');
    expect(url.toString(), 'https://api.sunshyne.cc/ocr');
    expect(authorization, 'Bearer jeton-court-terme');
    expect(apiKey, isNull);
    expect(contentType, contains('multipart/form-data'));
    expect(
      res.when(ok: (r) => r.text, err: (_) => null),
      'Thé dansant dimanche 15h',
    );
  });

  test("propage l'erreur du fournisseur de jeton sans appeler le serveur OCR",
      () async {
    var httpCalls = 0;
    final client = MockClient((_) async {
      httpCalls++;
      return http.Response('ok', 200);
    });
    final repo = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc',
      getToken: () async => const Result.err(
        AppError(AppErrorCode.unauthenticated, 'Reconnecte-toi.'),
      ),
      client: client,
    );

    final res = await repo.extractText(_sampleInput);
    expect(httpCalls, 0);
    expect(
      res.when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unauthenticated,
    );
  });

  test('traduit les statuts HTTP 401, 413, 415, 422, 503 et autres en AppError',
      () async {
    for (final (status, expectedCode) in [
      (401, AppErrorCode.unauthenticated),
      (413, AppErrorCode.validation),
      (415, AppErrorCode.validation),
      (422, AppErrorCode.validation),
      (503, AppErrorCode.unexpected),
      (500, AppErrorCode.unexpected),
    ]) {
      final client = MockClient((_) async {
        return http.Response(jsonEncode({'detail': 'err'}), status);
      });
      final repo = HttpOcrRepository(
        baseUrl: 'https://api.sunshyne.cc',
        getToken: _okToken,
        client: client,
      );
      final res = await repo.extractText(_sampleInput);
      final code = res.when(ok: (_) => null, err: (e) => e.code);
      expect(code, expectedCode, reason: 'status $status');
    }
  });

  test('gère un JSON invalide, un texte absent, un timeout ou une erreur réseau',
      () async {
    final badJson = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc',
      getToken: _okToken,
      client: MockClient((_) async => http.Response('not-json', 200)),
    );
    expect(
      (await badJson.extractText(_sampleInput))
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final emptyText = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc',
      getToken: _okToken,
      client: MockClient(
        (_) async => http.Response(jsonEncode({'text': '   '}), 200),
      ),
    );
    expect(
      (await emptyText.extractText(_sampleInput))
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.validation,
    );

    final timeoutRepo = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc',
      getToken: _okToken,
      client: MockClient((_) => throw TimeoutException('trop long')),
    );
    expect(
      (await timeoutRepo.extractText(_sampleInput))
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );

    final networkRepo = HttpOcrRepository(
      baseUrl: 'https://api.sunshyne.cc',
      getToken: _okToken,
      client: MockClient((_) => throw http.ClientException('unreachable')),
    );
    expect(
      (await networkRepo.extractText(_sampleInput))
          .when(ok: (_) => null, err: (e) => e.code),
      AppErrorCode.unexpected,
    );
  });
}
