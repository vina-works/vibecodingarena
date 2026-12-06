import 'package:vca_shared/vca_shared.dart';

import '../phone.dart';
import '../repositories/phone_repository.dart';

/// Enregistre le numéro saisi. Rend le numéro normalisé enregistré, ou null s'il est effacé.
/// Un numéro invalide est refusé ici, sans appeler le repository.
typedef SaveMyPhone = Future<Result<String?>> Function(String phone);

SaveMyPhone makeSaveMyPhone({required PhoneRepository repository}) {
  return (String phone) async {
    final normalizedRes = normalizePhone(phone);
    if (normalizedRes is Err<String?>) {
      return Result.err(normalizedRes.error);
    }
    final normalized = (normalizedRes as Ok<String?>).value;
    final saveRes = await repository.savePhone(normalized);
    if (saveRes is Err<void>) {
      return Result.err(saveRes.error);
    }
    return Result.ok(normalized);
  };
}
