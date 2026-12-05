import 'package:flutter/material.dart';

import 'auth_controller.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'new_password_page.dart';

/// Affiche la connexion ou l'accueil selon la session.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.controller, this.homeBuilder});

  final AuthController controller;

  /// Écran affiché une fois connecté. Par défaut, l'accueil simple de la feature auth.
  final Widget Function(BuildContext context, AuthController controller)? homeBuilder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.ready) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (controller.recovering) {
          return NewPasswordPage(controller: controller);
        }
        if (controller.profile == null) {
          return LoginPage(controller: controller);
        }
        return homeBuilder?.call(context, controller) ?? HomePage(controller: controller);
      },
    );
  }
}
