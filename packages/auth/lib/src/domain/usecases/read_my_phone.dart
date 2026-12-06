import 'package:vca_shared/vca_shared.dart';

import '../repositories/phone_repository.dart';

typedef ReadMyPhone = Future<Result<String?>> Function();
ReadMyPhone makeReadMyPhone({required PhoneRepository repository}) => repository.myPhone;
