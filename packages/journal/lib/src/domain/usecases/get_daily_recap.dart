import 'package:vca_shared/vca_shared.dart';

import '../entities/daily_recap.dart';
import 'list_journal_entries.dart';

typedef GetDailyRecap =
    Future<Result<DailyRecap>> Function({
      required String careRecipientId,
      required DateTime day,
    });

/// Les nouvelles du jour demandé, en conservant l'ordre du journal.
GetDailyRecap makeGetDailyRecap({required ListJournalEntries listEntries}) =>
    ({required String careRecipientId, required DateTime day}) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientError);
      }
      final res = await listEntries(careRecipientId: careRecipientId);
      return res.when(
        ok: (entries) => Result.ok(
          DailyRecap(
            careRecipientId: careRecipientId,
            day: DateTime(day.year, day.month, day.day),
            entries: [
              for (final entry in entries)
                if (entry.entryDate.year == day.year &&
                    entry.entryDate.month == day.month &&
                    entry.entryDate.day == day.day)
                  entry,
            ],
          ),
        ),
        err: Result.err,
      );
    };
