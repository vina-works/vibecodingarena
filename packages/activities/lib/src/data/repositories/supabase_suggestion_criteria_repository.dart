import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/suggestion_criteria.dart';
import '../../domain/repositories/suggestion_criteria_repository.dart';

const _loadError = AppError(AppErrorCode.unexpected, "Les suggestions n'ont pas pu se charger. Réessaie.");

/// Lit `care_recipients` par son nom de table : la table appartient à la feature
/// cercle, qu'on n'importe pas (règle 8). La RLS `care_recipients_select` ne
/// montre la fiche qu'au cercle, à son créateur et à l'EHPAD d'accueil.
class SupabaseSuggestionCriteriaRepository implements SuggestionCriteriaRepository {
  SupabaseSuggestionCriteriaRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<SuggestionCriteria>> suggestionCriteria({required String careRecipientId}) async {
    try {
      final row = await _client
          .from('care_recipients')
          .select('interests, city')
          .eq('id', careRecipientId)
          .maybeSingle();
      // Une fiche invisible n'est pas une fiche vide : on n'invite pas à la remplir.
      if (row == null) return const Result.err(_loadError);
      return Result.ok(suggestionCriteriaFromRow(row));
    } catch (_) {
      return const Result.err(_loadError);
    }
  }
}

/// Transforme `interests` et `city` d'une ligne de `public.care_recipients`.
/// Lève une erreur sur une ligne illisible : le repository la change en [AppError].
SuggestionCriteria suggestionCriteriaFromRow(Map<String, dynamic> row) => SuggestionCriteria(
      interests: [for (final interest in (row['interests'] as List?) ?? const []) interest as String],
      city: row['city'] as String?,
    );
