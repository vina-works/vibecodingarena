import 'package:vca_shared/vca_shared.dart';

import '../repositories/phone_repository.dart';

typedef GetMyPhone = Future<Result<String?>> Function();

/// Le numéro de téléphone du compte connecté, ou `null`.
GetMyPhone makeGetMyPhone({required PhoneRepository repository}) => repository.myPhone;
