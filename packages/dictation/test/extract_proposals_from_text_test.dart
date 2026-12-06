import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/item_extractor.dart';
import 'package:vca_dictation/src/domain/usecases/dictate_and_extract.dart'
    show maxDictationLength;
import 'package:vca_dictation/src/domain/usecases/extract_proposals_from_text.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeExtractor implements ItemExtractor {
  _FakeExtractor([this.result = const Result.ok(_knownProposals)]);

  Result<Proposals> result;
  final calls = <(String, String)>[];

  @override
  Future<Result<Proposals>> extract({
    required String careRecipientId,
    required String text,
  }) async {
    calls.add((careRecipientId, text));
    return result;
  }
}

const _knownProposals = Proposals(
  tasks: [ProposedTask(title: 'Dentiste', type: ProposedTaskType.rdv)],
  expenses: [ProposedExpense(title: 'Taxi', amount: 12.5)],
);

const _failure = AppError(AppErrorCode.unexpected, "Erreur d'extraction.");

void main() {
  test(
    'refuse un careRecipientId vide ou blanc, sans appeler l\'extracteur',
    () async {
      final extractor = _FakeExtractor();
      final extract = makeExtractProposalsFromText(extractor: extractor);

      final result = await extract(
        careRecipientId: '   ',
        text: 'Ordonnance Dr Martin',
      );

      expect(result, isA<Err<Proposals>>());
      expect((result as Err<Proposals>).error.code, AppErrorCode.validation);
      expect(extractor.calls, isEmpty);
    },
  );

  test(
    'refuse un texte vide ou blanc avec emptyDocumentTextError, sans appel',
    () async {
      final extractor = _FakeExtractor();
      final extract = makeExtractProposalsFromText(extractor: extractor);

      final result = await extract(careRecipientId: 'proche-1', text: '  \n  ');

      expect((result as Err<Proposals>).error, emptyDocumentTextError);
      expect(extractor.calls, isEmpty);
    },
  );

  test(
    'refuse un texte de maxDictationLength + 1 caractères avec documentTextTooLongError, sans appel',
    () async {
      final extractor = _FakeExtractor();
      final extract = makeExtractProposalsFromText(extractor: extractor);

      final result = await extract(
        careRecipientId: 'proche-1',
        text: 'a' * (maxDictationLength + 1),
      );

      expect((result as Err<Proposals>).error, documentTextTooLongError);
      expect(extractor.calls, isEmpty);
    },
  );

  test(
    'envoie le texte élagué et rend les propositions de l\'extracteur',
    () async {
      final extractor = _FakeExtractor();
      final extract = makeExtractProposalsFromText(extractor: extractor);

      final result = await extract(
        careRecipientId: 'proche-1',
        text: '  Ordonnance Dr Martin  ',
      );

      expect(extractor.calls, [('proche-1', 'Ordonnance Dr Martin')]);
      expect((result as Ok<Proposals>).value, _knownProposals);
    },
  );

  test('propage l\'erreur de l\'extracteur telle quelle', () async {
    final extractor = _FakeExtractor(const Result.err(_failure));
    final extract = makeExtractProposalsFromText(extractor: extractor);

    final result = await extract(
      careRecipientId: 'proche-1',
      text: 'Ordonnance Dr Martin',
    );

    expect((result as Err<Proposals>).error, _failure);
  });
}
