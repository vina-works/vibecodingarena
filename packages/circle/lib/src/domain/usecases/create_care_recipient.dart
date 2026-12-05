import 'package:vca_shared/vca_shared.dart';

import '../entities/care_recipient.dart';
import '../entities/care_recipient_city.dart';
import '../entities/care_recipient_interests.dart';
import '../repositories/care_recipient_repository.dart';

/// Longueur maximale du nom, la même que la contrainte de `care_recipients.full_name`.
const careRecipientNameMaxLength = 120;

const emptyNameError = AppError(AppErrorCode.validation, 'Écris le nom de ton proche.');

const nameTooLongError = AppError(
  AppErrorCode.validation,
  'Le nom de ton proche fait $careRecipientNameMaxLength caractères au plus.',
);

typedef CreateCareRecipient = Future<Result<CareRecipient>> Function(
    {required String fullName, String? city, List<String> interests});

/// Crée une personne aidée et son cercle, dont l'utilisateur devient membre `principal`.
/// Un nom vide ou trop long, ou une ville de mauvaise longueur, est refusé ici, sans
/// rien demander à la base, tout comme un centre d'intérêt refusé. La ville et les
/// centres d'intérêt sont facultatifs : une ville vide n'est pas enregistrée.
CreateCareRecipient makeCreateCareRecipient({required CareRecipientRepository repository}) =>
    ({required String fullName, String? city, List<String> interests = const []}) async {
      final name = fullName.trim();
      if (name.isEmpty) return const Result.err(emptyNameError);
      // Postgres compte les caractères comme `runes`, pas comme `length` (UTF-16).
      if (name.runes.length > careRecipientNameMaxLength) return const Result.err(nameTooLongError);
      final String? cleanCity;
      switch (normalizeCareRecipientCity(city)) {
        case Ok(:final value):
          cleanCity = value;
        case Err(:final error):
          return Result.err(error);
      }
      return normalizeCareRecipientInterests(interests).when(
        ok: (cleanInterests) =>
            repository.createCareRecipient(fullName: name, city: cleanCity, interests: cleanInterests),
        err: (error) async => Result.err(error),
      );
    };
