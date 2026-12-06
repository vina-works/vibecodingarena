import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/monthly_recap.dart';
import '../../domain/repositories/recap_repository.dart';

const _forbidden = AppError(
  AppErrorCode.forbidden,
  'Tu n\'as pas accès aux Carnets du mois de cette personne.',
);
const _unauthenticated = AppError(
  AppErrorCode.unauthenticated,
  'Connecte-toi pour accéder aux Carnets du mois.',
);
const _notFound = AppError(
  AppErrorCode.notFound,
  'Ce Carnet du mois est introuvable.',
);
const _unexpected = AppError(
  AppErrorCode.unexpected,
  'Impossible de charger les Carnets du mois. Réessaie dans un instant.',
);
const _generateFailed = AppError(
  AppErrorCode.unexpected,
  'La génération du Carnet du mois a échoué. Réessaie dans un instant.',
);

class SupabaseRecapRepository implements RecapRepository {
  SupabaseRecapRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<List<RecapResident>>> listEhpadResidents({
    required String ehpadId,
  }) async {
    try {
      final rows = await _client
          .from('care_recipients')
          .select('id, full_name')
          .eq('ehpad_id', ehpadId)
          .order('full_name', ascending: true);
      return Result.ok([
        for (final row in rows)
          RecapResident(
            id: row['id'] as String,
            fullName: row['full_name'] as String,
          ),
      ]);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbidden : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  @override
  Future<Result<List<MonthlyRecap>>> listMonthlyRecaps({
    required String careRecipientId,
  }) async {
    try {
      final rows = await _client
          .from('monthly_recaps')
          .select(
            'id, care_recipient_id, period_month, storage_path, '
            'title, summary_stats, generated_at',
          )
          .eq('care_recipient_id', careRecipientId)
          .order('period_month', ascending: false);
      return Result.ok([for (final row in rows) monthlyRecapFromRow(row)]);
    } on PostgrestException catch (e) {
      return Result.err(e.code == '42501' ? _forbidden : _unexpected);
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }

  @override
  Future<Result<String>> getRecapDownloadUrl({
    required String storagePath,
  }) async {
    try {
      final signed = await _client.storage
          .from('monthly-recaps')
          .createSignedUrl(storagePath, 300);
      return Result.ok(signed);
    } on StorageException catch (e) {
      final status = int.tryParse(e.statusCode ?? '');
      if (status == 401) return const Result.err(_unauthenticated);
      if (status == 403) return const Result.err(_forbidden);
      if (status == 404) return const Result.err(_notFound);
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Impossible de préparer le téléchargement du PDF.',
        ),
      );
    } catch (_) {
      return const Result.err(
        AppError(
          AppErrorCode.unexpected,
          'Impossible de préparer le téléchargement du PDF.',
        ),
      );
    }
  }

  @override
  Future<Result<MonthlyRecap>> generateMonthlyRecap({
    required String careRecipientId,
    required String periodMonth,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'generate-monthly-recap',
        body: {
          'mode': 'single',
          'care_recipient_id': careRecipientId,
          'period_month': periodMonth,
        },
      );
      final data = response.data;
      if (data is Map && data['recap'] is Map) {
        return Result.ok(
          monthlyRecapFromRow(Map<String, dynamic>.from(data['recap'] as Map)),
        );
      }
      return const Result.err(_generateFailed);
    } on FunctionException catch (e) {
      if (e.status == 401) return const Result.err(_unauthenticated);
      if (e.status == 403) return const Result.err(_forbidden);
      if (e.status == 404) return const Result.err(_notFound);
      if (e.status == 400) {
        final msg = _extractMessage(e.details) ?? 'Demande invalide.';
        return Result.err(AppError(AppErrorCode.validation, msg));
      }
      return const Result.err(_generateFailed);
    } catch (_) {
      return const Result.err(_generateFailed);
    }
  }
}

String? _extractMessage(Object? details) {
  if (details is Map && details['message'] is String) {
    final text = (details['message'] as String).trim();
    if (text.isNotEmpty) return text;
  }
  return null;
}
