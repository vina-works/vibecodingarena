import 'package:vca_shared/vca_shared.dart';

import '../entities/journal_entry.dart';
import '../repositories/journal_repository.dart';

typedef CreateJournalEntry = Future<Result<JournalEntry>> Function({
  required String ehpadId,
  required String careRecipientId,
  required String content,
  String? title,
  String? mood,
  String? meal,
  DateTime? entryDate,
});

/// Publie une nouvelle dans le journal EHPAD d'un résident.
CreateJournalEntry makeCreateJournalEntry({
  required JournalRepository repository,
}) {
  return ({
    required String ehpadId,
    required String careRecipientId,
    required String content,
    String? title,
    String? mood,
    String? meal,
    DateTime? entryDate,
  }) async {
    if (ehpadId.trim().isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, 'Structure EHPAD introuvable.'),
      );
    }
    if (careRecipientId.trim().isEmpty) {
      return const Result.err(
        AppError(AppErrorCode.validation, "Choisis d'abord un résident."),
      );
    }

    final cleanTitle = title?.trim() ?? '';
    if (cleanTitle.length > 120) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le titre doit faire 120 caractères au plus.',
        ),
      );
    }

    final cleanContent = content.trim();
    if (cleanContent.isEmpty || cleanContent.length > 2000) {
      return const Result.err(
        AppError(
          AppErrorCode.validation,
          'Le message doit faire entre 1 et 2000 caractères.',
        ),
      );
    }

    final cleanMood = mood?.trim() ?? '';
    final cleanMeal = meal?.trim() ?? '';
    final targetDate = entryDate ?? DateTime.now();

    return repository.createJournalEntry(
      ehpadId: ehpadId.trim(),
      careRecipientId: careRecipientId.trim(),
      title: cleanTitle.isEmpty ? null : cleanTitle,
      content: cleanContent,
      mood: cleanMood.isEmpty ? null : cleanMood,
      meal: cleanMeal.isEmpty ? null : cleanMeal,
      entryDate: DateTime(targetDate.year, targetDate.month, targetDate.day),
    );
  };
}
