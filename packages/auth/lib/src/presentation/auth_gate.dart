import 'package:flutter/material.dart';

import 'auth_brand.dart';
import 'auth_controller.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'new_password_page.dart';

/// Affiche la connexion ou l'accueil selon la session.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.controller,
    this.homeBuilder,
    this.showSignUp = true,
    this.brand,
  });

  final AuthController controller;

  /// Faux quand l'app ne laisse pas créer de compte soi-même : dans l'app Aîné,
  /// c'est la famille qui crée le compte de la personne aidée.
  final bool showSignUp;

  /// Nom et logo de l'app, au-dessus des champs. Sans eux, l'écran n'en montre pas.
  final AuthBrand? brand;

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
          return NewPasswordPage(controller: controller, brand: brand);
        }
        if (controller.profile == null) {
          return LoginPage(controller: controller, showSignUp: showSignUp, brand: brand);
        }
        return homeBuilder?.call(context, controller) ?? HomePage(controller: controller);
      },
    );
  }
}
