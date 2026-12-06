import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/ocr_document.dart';
import '../../domain/repositories/ocr_repository.dart';
import 'supabase_ocr_token_provider.dart';

/// Appelle la route POST /ocr de la passerelle HTTP en multipart/form-data
/// avec un jeton court terme `Authorization: Bearer <token>`.
class HttpOcrRepository implements OcrRepository {
  HttpOcrRepository({
    required String baseUrl,
    required this.getToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 60),
  })  : _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
        _client = client ?? http.Client();

  final String _baseUrl;
  final OcrTokenProvider getToken;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<Result<OcrResult>> extractText(OcrImageInput input) async {
    final tokenResult = await getToken();
    final String token;
    switch (tokenResult) {
      case Err(:final error):
        return Result.err(error);
      case Ok(:final value):
        token = value;
    }

    try {
      final uri = Uri.parse('$_baseUrl/ocr');
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            input.bytes,
            filename: input.fileName,
          ),
        );

      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          return const Result.err(
            AppError(
              AppErrorCode.unexpected,
              'Réponse inattendue du service OCR.',
            ),
          );
        }
        final text = (decoded['text'] as String? ?? '').trim();
        if (text.isEmpty) {
          return const Result.err(
            AppError(
              AppErrorCode.validation,
              "Aucun texte n'a été reconnu sur cette image.",
            ),
          );
        }
        return Result.ok(OcrResult(text: text));
      }

      if (response.statusCode == 401) {
        return const Result.err(
          AppError(
            AppErrorCode.unauthenticated,
            "L'autorisation du service OCR a expiré, réessaie.",
          ),
        );
      }
      if (response.statusCode == 413) {
        return const Result.err(
          AppError(
            AppErrorCode.validation,
            "L'image est trop lourde ou trop grande pour le service OCR.",
          ),
        );
      }
      if (response.statusCode == 415 || response.statusCode == 422) {
        return const Result.err(
          AppError(
            AppErrorCode.validation,
            "Ce fichier image n'est pas lisible par le service OCR.",
          ),
        );
      }
      if (response.statusCode == 503) {
        return const Result.err(
          AppError(
            AppErrorCode.unexpected,
            'Le service OCR est occupé, réessaie dans un instant.',
          ),
        );
      }
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Le service OCR a rencontré une erreur, réessaie.',
        ),
      );
    } on TimeoutException {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'La lecture de l\'image a pris trop de temps, réessaie.',
        ),
      );
    } on FormatException {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Réponse illisible du service OCR.',
        ),
      );
    } on http.ClientException {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Impossible de joindre le service OCR.',
        ),
      );
    } catch (_) {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Une erreur est survenue pendant la lecture OCR.',
        ),
      );
    }
  }
}
