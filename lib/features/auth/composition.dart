import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_auth_repository.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/usecases/get_current_profile.dart';
import 'domain/usecases/sign_in.dart';
import 'domain/usecases/sign_out.dart';
import 'domain/usecases/sign_up.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class AuthUseCases {
  const AuthUseCases({
    required this.signIn,
    required this.signUp,
    required this.signOut,
    required this.getCurrentProfile,
  });

  final SignIn signIn;
  final SignUp signUp;
  final SignOut signOut;
  final GetCurrentProfile getCurrentProfile;

  factory AuthUseCases.fromRepository(AuthRepository repository) => AuthUseCases(
        signIn: makeSignIn(repository: repository),
        signUp: makeSignUp(repository: repository),
        signOut: makeSignOut(repository: repository),
        getCurrentProfile: makeGetCurrentProfile(repository: repository),
      );
}

AuthUseCases composeAuth(SupabaseClient client) =>
    AuthUseCases.fromRepository(SupabaseAuthRepository(client));
