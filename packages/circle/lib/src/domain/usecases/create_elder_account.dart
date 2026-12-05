import 'package:vca_shared/vca_shared.dart';

import '../repositories/elder_account_repository.dart';

/// La même longueur minimale que pour un nouveau mot de passe dans `packages/auth`.
const elderPasswordMinLength = 8;

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

const invalidElderEmailError = AppError(AppErrorCode.validation, "Écris l'adresse e-mail de ton proche.");
const emptyElderPasswordError = AppError(AppErrorCode.validation, 'Choisis un mot de passe pour ton proche.');
const shortElderPasswordError = AppError(
  AppErrorCode.validation,
  'Le mot de passe fait au moins $elderPasswordMinLength caractères.',
);

typedef CreateElderAccount = Future<Result<String>> Function(
    {required String careRecipientId, required String email, required String password});

/// Crée le compte Aîné d'une personne aidée et retourne l'identifiant du compte.
/// Un e-mail ou un mot de passe invalide est refusé ici, sans rien envoyer. Le mot
/// de passe part tel quel : une espace voulue en fait partie.
CreateElderAccount makeCreateElderAccount({required ElderAccountRepository repository}) =>
    ({required careRecipientId, required email, required password}) async {
      final address = email.trim();
      if (!_emailPattern.hasMatch(address)) return const Result.err(invalidElderEmailError);
      if (password.isEmpty) return const Result.err(emptyElderPasswordError);
      if (password.length < elderPasswordMinLength) return const Result.err(shortElderPasswordError);
      return repository.createElderAccount(careRecipientId: careRecipientId, email: address, password: password);
    };
