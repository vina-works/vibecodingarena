import 'package:flutter/material.dart';

import 'package:vca_auth/vca_auth.dart';

import 'shell.dart';

class App extends StatelessWidget {
  const App({super.key, required this.auth, this.features});

  final AuthController auth;

  /// Sans features (scénarios d'auth), l'app garde l'accueil simple de la feature auth.
  final FamilyFeatures? features;

  @override
  Widget build(BuildContext context) {
    final features = this.features;
    return MaterialApp(
      title: 'Vibe Coding Arena',
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
      home: AuthGate(
        controller: auth,
        homeBuilder: features == null
            ? null
            : (context, controller) => FamilyShell.fromFeatures(
                  features,
                  onSignOut: controller.busy ? null : controller.signOut,
                ),
      ),
    );
  }
}
