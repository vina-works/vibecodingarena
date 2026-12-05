// API publique de la feature auth. Les autres features n'importent que ce fichier.
export '../../shared/access/app_role.dart';
export 'composition.dart' show AuthUseCases, composeAuth;
export 'domain/entities/profile.dart';
export 'presentation/auth_controller.dart';
export 'presentation/auth_gate.dart';
