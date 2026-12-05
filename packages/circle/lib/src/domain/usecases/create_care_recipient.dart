import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../repositories/care_recipient_repository.dart';

/// Longueur maximale du nom, la même que la contrainte de `care_recipients.full_name`.
const careRecipientNameMaxLength = 120;

const emptyNameError = AppError(AppErrorCode.validation, 'Écris le nom de ton proche.');

const nameTooLongError = AppError(
  AppErrorCode.validation,
  'Le nom de ton proche fait $careRecipientNameMaxLength caractères au plus.',
);

typedef CreateCareRecipient = Future<Result<CareRecipient>> Function({required String fullName});

/// Crée une personne aidée et son cercle, dont l'utilisateur devient membre `principal`.
/// Un nom vide ou trop long est refusé ici, sans rien demander à la base.
CreateCareRecipient makeCreateCareRecipient({required CareRecipientRepository repository}) =>
    ({required String fullName}) async {
      final name = fullName.trim();
      if (name.isEmpty) return const Result.err(emptyNameError);
      // Postgres compte les caractères comme `runes`, pas comme `length` (UTF-16).
      if (name.runes.length > careRecipientNameMaxLength) return const Result.err(nameTooLongError);
      return repository.createCareRecipient(fullName: name);
    };
