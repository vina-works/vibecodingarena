import 'package:vca_shared/vca_shared.dart';

import '../entities/proposals.dart';
import '../repositories/item_extractor.dart';
// La borne de 4000 caractères est celle de l'Edge Function extract-items, la même que pour la dictée.
import 'dictate_and_extract.dart' show maxDictationLength;

const noCareRecipientToScanError =
    AppError(AppErrorCode.validation, 'Choisis la personne aidée avant de lire un document.');
const emptyDocumentTextError = AppError(AppErrorCode.validation,
    "Le texte du document est vide. Corrige-le ou choisis une autre photo.");
const documentTextTooLongError = AppError(AppErrorCode.validation,
    'Le texte du document est trop long. Coupe-le en plusieurs parties plus courtes.');

typedef ExtractProposalsFromText = Future<Result<Proposals>> Function(
    {required String careRecipientId, required String text});

/// « Extraire les propositions » d'un texte de document : le texte relu par
/// l'aidant part à l'extraction, rien n'est enregistré.
ExtractProposalsFromText makeExtractProposalsFromText({required ItemExtractor extractor}) =>
    ({required String careRecipientId, required String text}) async {
      if (careRecipientId.trim().isEmpty) {
        return const Result.err(noCareRecipientToScanError);
      }
      final clean = text.trim();
      if (clean.isEmpty) return const Result.err(emptyDocumentTextError);
      if (clean.length > maxDictationLength) {
        return const Result.err(documentTextTooLongError);
      }
      return extractor.extract(careRecipientId: careRecipientId, text: clean);
    };
