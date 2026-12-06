import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import 'data/repositories/supabase_auth_repository.dart';
import 'data/repositories/supabase_phone_repository.dart';
import 'domain/auth_texts.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/repositories/phone_repository.dart';
import 'domain/usecases/get_my_phone.dart';
import 'domain/usecases/get_current_profile.dart';
import 'domain/usecases/request_password_reset.dart';
import 'domain/usecases/sign_in.dart';
import 'domain/usecases/sign_out.dart';
import 'domain/usecases/sign_up.dart';
import 'domain/usecases/update_my_phone.dart';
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
    this.texts = AuthTexts.tutoiement,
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

  /// Les phrases à « tu » ou à « vous » : le contrôleur et les écrans les lisent ici.
  final AuthTexts texts;

  factory AuthUseCases.fromRepository(
    AuthRepository repository, {
    Stream<AppError> linkFailed = const Stream<AppError>.empty(),
    AuthTexts texts = AuthTexts.tutoiement,
  }) =>
      AuthUseCases(
        signIn: makeSignIn(repository: repository, texts: texts),
        signUp: makeSignUp(repository: repository),
        signOut: makeSignOut(repository: repository),
        getCurrentProfile: makeGetCurrentProfile(repository: repository),
        requestPasswordReset: makeRequestPasswordReset(repository: repository),
        updatePassword: makeUpdatePassword(repository: repository),
        passwordRecoveryStarted: repository.passwordRecoveryStarted,
        linkFailed: linkFailed,
        texts: texts,
      );
}

AuthUseCases composeAuth(
  SupabaseClient client, {
  String? redirectTo,
  AuthTexts texts = AuthTexts.tutoiement,
}) {
  final repository = SupabaseAuthRepository(
    client,
    redirectTo: redirectTo,
    texts: texts,
  );
  return AuthUseCases.fromRepository(
    repository,
    linkFailed: repository.linkFailed,
    texts: texts,
  );
}

/// Le téléphone du compte connecté : le lire et l'enregistrer. À part
/// d'[AuthUseCases], dont la forme ne change pas pour les apps existantes.
class MyPhoneUseCases {
  const MyPhoneUseCases({required this.getMyPhone, required this.updateMyPhone});

  factory MyPhoneUseCases.fromRepository(PhoneRepository repository) => MyPhoneUseCases(
        getMyPhone: makeGetMyPhone(repository: repository),
        updateMyPhone: makeUpdateMyPhone(repository: repository),
      );

  final GetMyPhone getMyPhone;
  final UpdateMyPhone updateMyPhone;
}

MyPhoneUseCases composeMyPhone(SupabaseClient client) =>
    MyPhoneUseCases.fromRepository(SupabasePhoneRepository(client));
