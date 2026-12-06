import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:vca_shared/vca_shared.dart';

import '../composition.dart';
import '../domain/auth_texts.dart';
import '../domain/entities/profile.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._useCases);

  final AuthUseCases _useCases;

  /// Les phrases de l'app (tutoiement par défaut) : les écrans les lisent ici.
  AuthTexts get texts => _useCases.texts;
  StreamSubscription<void>? _recoverySub;
  StreamSubscription<AppError>? _linkFailedSub;

  Profile? profile;
  String? error;
  String? info;
  bool busy = false;
  bool ready = false;

  /// Vrai quand l'utilisateur a ouvert un lien de récupération et doit
  /// choisir un nouveau mot de passe.
  bool recovering = false;

  Future<void> init() async {
    _recoverySub = _useCases.passwordRecoveryStarted.listen((_) {
      recovering = true;
      error = null;
      info = null;
      notifyListeners();
    });
    _linkFailedSub = _useCases.linkFailed.listen((failure) {
      error = failure.message;
      info = null;
      notifyListeners();
    });
    final res = await _useCases.getCurrentProfile();
    profile = res.when(ok: (p) => p, err: (_) => null);
    ready = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _recoverySub?.cancel();
    _linkFailedSub?.cancel();
    super.dispose();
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
              info = texts.accountCreated;
            }
          },
          err: (e) => error = e.message,
        );
      });

  Future<void> signOut() => _run(() async {
        final res = await _useCases.signOut();
        res.when(
          ok: (_) {
            profile = null;
            recovering = false;
          },
          err: (e) => error = e.message,
        );
      });

  Future<void> requestPasswordReset(String email) => _run(() async {
        final res = await _useCases.requestPasswordReset(email);
        res.when(
          ok: (_) => info = "Si un compte existe avec cette adresse, un e-mail "
              "vient d'être envoyé avec un lien pour choisir un nouveau mot de passe.",
          err: (e) => error = e.message,
        );
      });

  Future<void> updatePassword(String password, String confirmation) =>
      _run(() async {
        final res = await _useCases.updatePassword(
          password: password,
          confirmation: confirmation,
        );
        await res.when(
          ok: (_) async {
            recovering = false;
            final p = await _useCases.getCurrentProfile();
            profile = p.when(ok: (v) => v, err: (_) => null);
            info = 'Mot de passe mis à jour.';
          },
          err: (e) async => error = e.message,
        );
      });

  /// Abandonne la récupération : on ferme la session ouverte par le lien.
  Future<void> cancelRecovery() => signOut();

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
