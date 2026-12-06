import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dictation/src/domain/entities/proposals.dart';
import 'package:vca_dictation/src/domain/repositories/item_extractor.dart';
import 'package:vca_dictation/src/domain/repositories/transcriber.dart';
import 'package:vca_dictation/src/domain/usecases/dictate_and_extract.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeTranscriber implements Transcriber {
  _FakeTranscriber(this.result, {this.partialsToEmit = const []});
  final Result<String> result;
  final List<String> partialsToEmit;
  Stream<Uint8List>? receivedAudio;

  @override
  Future<Result<String>> transcribeStream({
    required Stream<Uint8List> audio,
    void Function(String text)? onPartial,
    DictationCancellation? cancellation,
  }) async {
    receivedAudio = audio;
    for (final p in partialsToEmit) {
      onPartial?.call(p);
    }
    return result;
  }
}

class _FakeExtractor implements ItemExtractor {
  _FakeExtractor(this.result);
  final Result<Proposals> result;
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

const _proposals = Proposals(
  tasks: [ProposedTask(title: 'Pharmacie', type: ProposedTaskType.course)],
  expenses: [ProposedExpense(title: 'Taxi', amount: 23.5)],
);
const _failure = AppError(AppErrorCode.unexpected, 'Échec.');

void main() {
  test("transcrit l'audio puis extrait les propositions du texte", () async {
    final transcriber = _FakeTranscriber(
      const Result.ok('  Acheter du pain  '),
    );
    final extractor = _FakeExtractor(const Result.ok(_proposals));
    final dictate = makeDictateAndExtract(
      transcriber: transcriber,
      extractor: extractor,
    );
    final audio = Stream<Uint8List>.value(Uint8List(0));

    final result = await dictate(careRecipientId: 'proche-1', audio: audio);

    expect(transcriber.receivedAudio, audio);
    expect(extractor.calls, [('proche-1', 'Acheter du pain')]);
    final value = (result as Ok<Dictation>).value;
    expect(value.text, 'Acheter du pain');
    expect(value.proposals.tasks.single.title, 'Pharmacie');
    expect(value.proposals.expenses.single.amount, 23.5);
  });

  test('transmet les partiels au callback onPartial', () async {
    final transcriber = _FakeTranscriber(
      const Result.ok('Acheter du pain'),
      partialsToEmit: ['Acheter', 'Acheter du', 'Acheter du pain'],
    );
    final extractor = _FakeExtractor(const Result.ok(_proposals));
    final dictate = makeDictateAndExtract(
      transcriber: transcriber,
      extractor: extractor,
    );
    final audio = Stream<Uint8List>.value(Uint8List(0));
    final partials = <String>[];

    await dictate(
      careRecipientId: 'proche-1',
      audio: audio,
      onPartial: partials.add,
    );

    expect(partials, ['Acheter', 'Acheter du', 'Acheter du pain']);
  });

  test('refuse sans personne aidée, sans rien transcrire', () async {
    final transcriber = _FakeTranscriber(const Result.ok('texte'));
    final dictate = makeDictateAndExtract(
      transcriber: transcriber,
      extractor: _FakeExtractor(const Result.ok(_proposals)),
    );
    final audio = Stream<Uint8List>.value(Uint8List(0));

    final result = await dictate(careRecipientId: ' ', audio: audio);

    expect((result as Err).error, noCareRecipientToDictateError);
    expect(transcriber.receivedAudio, isNull);
  });

  test(
    "renvoie l'erreur de la transcription sans appeler l'extraction",
    () async {
      final extractor = _FakeExtractor(const Result.ok(_proposals));
      final dictate = makeDictateAndExtract(
        transcriber: _FakeTranscriber(const Result.err(_failure)),
        extractor: extractor,
      );
      final audio = Stream<Uint8List>.value(Uint8List(0));

      final result = await dictate(careRecipientId: 'proche-1', audio: audio);

      expect((result as Err).error, _failure);
      expect(extractor.calls, isEmpty);
    },
  );

  test(
    "un texte vide donne une phrase claire, sans appeler l'extraction",
    () async {
      final extractor = _FakeExtractor(const Result.ok(_proposals));
      final dictate = makeDictateAndExtract(
        transcriber: _FakeTranscriber(const Result.ok(' \n ')),
        extractor: extractor,
      );
      final audio = Stream<Uint8List>.value(Uint8List(0));

      final result = await dictate(careRecipientId: 'proche-1', audio: audio);

      expect((result as Err).error, emptyDictationError);
      expect(extractor.calls, isEmpty);
    },
  );

  test('un texte trop long est refusé avant de partir', () async {
    final extractor = _FakeExtractor(const Result.ok(_proposals));
    final dictate = makeDictateAndExtract(
      transcriber: _FakeTranscriber(Result.ok('a' * (maxDictationLength + 1))),
      extractor: extractor,
    );
    final audio = Stream<Uint8List>.value(Uint8List(0));

    final result = await dictate(careRecipientId: 'proche-1', audio: audio);

    expect((result as Err).error, dictationTooLongError);
    expect(extractor.calls, isEmpty);
  });

  test("renvoie l'erreur de l'extraction", () async {
    final dictate = makeDictateAndExtract(
      transcriber: _FakeTranscriber(const Result.ok('texte')),
      extractor: _FakeExtractor(const Result.err(_failure)),
    );
    final audio = Stream<Uint8List>.value(Uint8List(0));

    final result = await dictate(careRecipientId: 'proche-1', audio: audio);

    expect((result as Err).error, _failure);
  });
}
