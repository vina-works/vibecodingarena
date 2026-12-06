import 'package:vca_shared/vca_shared.dart';

import '../repositories/phone_repository.dart';
import '../validation.dart';

typedef UpdateMyPhone = Future<Result<void>> Function(String phone);

/// Enregistre le numéro saisi, nettoyé de ses espaces, points et tirets.
/// Un champ vide efface le numéro.
UpdateMyPhone makeUpdateMyPhone({required PhoneRepository repository}) => (phone) async {
      final trimmed = phone.trim();
      if (trimmed.isEmpty) return repository.updateMyPhone(null);
      final cleaned = normalizePhone(trimmed);
      if (cleaned == null) return const Result.err(invalidPhone);
      return repository.updateMyPhone(cleaned);
    };
