/// API publique de la feature auth. Les apps et les autres features n'importent que ce fichier.
library;

export 'package:vca_shared/vca_shared.dart' show AppRole;

export 'src/composition.dart' show AuthUseCases, MyPhoneUseCases, composeAuth, composeMyPhone;
export 'src/domain/auth_texts.dart';
export 'src/domain/entities/profile.dart';
export 'src/domain/repositories/auth_repository.dart';
export 'src/domain/repositories/phone_repository.dart';
export 'src/domain/usecases/get_my_phone.dart' show GetMyPhone;
export 'src/domain/usecases/update_my_phone.dart' show UpdateMyPhone;
export 'src/presentation/auth_brand.dart';
export 'src/presentation/auth_controller.dart';
export 'src/presentation/auth_gate.dart';
