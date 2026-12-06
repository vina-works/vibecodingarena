import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import 'data/repositories/supabase_auth_repository.dart';
import 'data/repositories/supabase_phone_repository.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/usecases/get_current_profile.dart';
import 'domain/usecases/read_my_phone.dart';
import 'domain/usecases/request_password_reset.dart';
import 'domain/usecases/save_my_phone.dart';
import 'domain/usecases/sign_in.dart';
import 'domain/usecases/sign_out.dart';
import 'domain/usecases/sign_up.dart';
import 'domain/usecases/update_password.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class AuthUseCases {
  const AuthUseCases({
    required this.signIn,
    required this.signUp,
    required this.signOut,
    required this.getCurrentProfile,
    required this.requestPasswordReset,
    required this.updatePassword,
    required this.passwordRecoveryStarted,
    this.linkFailed = const Stream<AppError>.empty(),
  });

  final SignIn signIn;
  final SignUp signUp;
  final SignOut signOut;
  final GetCurrentProfile getCurrentProfile;
  final RequestPasswordReset requestPasswordReset;
  final UpdatePassword updatePassword;
  final Stream<void> passwordRecoveryStarted;

  /// Émet quand un lien reçu par e-mail ne marche plus (expiré, déjà utilisé).
  final Stream<AppError> linkFailed;

  factory AuthUseCases.fromRepository(
    AuthRepository repository, {
    Stream<AppError> linkFailed = const Stream<AppError>.empty(),
  }) =>
      AuthUseCases(
        signIn: makeSignIn(repository: repository),
        signUp: makeSignUp(repository: repository),
        signOut: makeSignOut(repository: repository),
        getCurrentProfile: makeGetCurrentProfile(repository: repository),
        requestPasswordReset: makeRequestPasswordReset(repository: repository),
        updatePassword: makeUpdatePassword(repository: repository),
        passwordRecoveryStarted: repository.passwordRecoveryStarted,
        linkFailed: linkFailed,
      );
}

AuthUseCases composeAuth(SupabaseClient client, {String? redirectTo}) {
  final repository = SupabaseAuthRepository(client, redirectTo: redirectTo);
  return AuthUseCases.fromRepository(
    repository,
    linkFailed: repository.linkFailed,
  );
}

/// Les use cases du téléphone, à part d'[AuthUseCases] pour ne pas changer sa signature.
class MyPhoneUseCases {
  const MyPhoneUseCases({required this.read, required this.save});
  final ReadMyPhone read;
  final SaveMyPhone save;
}

MyPhoneUseCases composeMyPhone(SupabaseClient client) {
  final repository = SupabasePhoneRepository(client);
  return MyPhoneUseCases(
    read: makeReadMyPhone(repository: repository),
    save: makeSaveMyPhone(repository: repository),
  );
}
