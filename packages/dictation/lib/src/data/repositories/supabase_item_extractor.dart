import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/proposals.dart';
import '../../domain/repositories/item_extractor.dart';

const invalidResponseError = AppError(
  AppErrorCode.unexpected,
  "Je n'ai pas compris la réponse. Réessaie dans un instant.",
);
const _forbidden = AppError(
  AppErrorCode.forbidden,
  "Tu n'as pas accès au planning de cette personne.",
);
const _unauthenticated = AppError(
  AppErrorCode.unauthenticated,
  'Reconnecte-toi pour utiliser l\'ajout assisté.',
);
const _unexpected = AppError(
  AppErrorCode.unexpected,
  "Le texte n'a pas pu être analysé. Réessaie dans un instant.",
);

/// Extraction par l'Edge Function `extract-items`. Seul le texte part, jamais
/// l'audio ; la fonction vérifie l'appartenance au cercle et n'écrit rien.
class SupabaseItemExtractor implements ItemExtractor {
  SupabaseItemExtractor(this._client);

  final SupabaseClient _client;

  @override
  Future<Result<Proposals>> extract({
    required String careRecipientId,
    required String text,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'extract-items',
        body: {'care_recipient_id': careRecipientId, 'text': text},
      );
      return proposalsFromResponse(response.data);
    } on FunctionException catch (e) {
      return Result.err(switch (e.status) {
        401 => _unauthenticated,
        403 => _forbidden,
        _ => _unexpected,
      });
    } catch (_) {
      return const Result.err(_unexpected);
    }
  }
}

/// Lit la réponse `{tasks: [...], expenses: [...]}`. Une seule entrée mal formée
/// rejette toute la réponse : mieux vaut aucune proposition qu'une proposition fausse.
Result<Proposals> proposalsFromResponse(Object? data) {
  try {
    if (data is! Map) throw const FormatException('réponse');
    final tasks = data['tasks'];
    final expenses = data['expenses'];
    if (tasks is! List || expenses is! List) {
      throw const FormatException('listes');
    }
    return Result.ok(
      Proposals(
        tasks: [for (final item in tasks) _task(item)],
        expenses: [for (final item in expenses) _expense(item)],
      ),
    );
  } on FormatException {
    return const Result.err(invalidResponseError);
  }
}

ProposedTask _task(Object? item) {
  if (item is! Map) throw const FormatException('tâche');
  final rawType = item['type'];
  final type = rawType is String ? ProposedTaskType.fromName(rawType) : null;
  if (type == null) throw const FormatException('type');
  final note = item['note'] ?? '';
  if (note is! String) throw const FormatException('note');
  return ProposedTask(
    title: _title(item),
    type: type,
    dueAt: _date(item['due_at']),
    note: note.trim(),
  );
}

ProposedExpense _expense(Object? item) {
  if (item is! Map) throw const FormatException('dépense');
  final amount = item['amount'];
  if (amount is! num || !amount.isFinite || amount < 0) {
    throw const FormatException('montant');
  }
  return ProposedExpense(
    title: _title(item),
    amount: amount.toDouble(),
    date: _date(item['date']),
  );
}

String _title(Map<dynamic, dynamic> item) {
  final title = item['title'];
  if (title is! String || title.trim().isEmpty) {
    throw const FormatException('titre');
  }
  return title.trim();
}

DateTime? _date(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const FormatException('date');
  return DateTime.parse(value);
}
