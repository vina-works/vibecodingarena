import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/profile.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._useCases);

  final AuthUseCases _useCases;

  Profile? profile;
  String? error;
  String? info;
  bool busy = false;
  bool ready = false;

  Future<void> init() async {
    final res = await _useCases.getCurrentProfile();
    profile = res.when(ok: (p) => p, err: (_) => null);
    ready = true;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) => _run(() async {
        final res = await _useCases.signIn(email: email, password: password);
        res.when(ok: (p) => profile = p, err: (e) => error = e.message);
      });

  Future<void> signUp(String email, String password, String displayName) =>
      _run(() async {
        final res = await _useCases.signUp(
          email: email,
          password: password,
          displayName: displayName,
        );
        res.when(
          ok: (p) {
            profile = p;
            if (p == null) {
              info = 'Compte créé. Confirme ton adresse e-mail pour te connecter.';
            }
          },
          err: (e) => error = e.message,
        );
      });

  Future<void> signOut() => _run(() async {
        final res = await _useCases.signOut();
        res.when(ok: (_) => profile = null, err: (e) => error = e.message);
      });

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();
    await action();
    busy = false;
    notifyListeners();
  }
}
