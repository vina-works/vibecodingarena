import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dsm/vca_dsm.dart';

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
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Gabarit famille du design system ; le soir, le thème sombre suit le
      // réglage du téléphone.
      theme: buildSimoneTheme(taille: SimoneTaille.famille),
      darkTheme: buildSimoneTheme(
        mode: SimoneThemeMode.sombre,
        taille: SimoneTaille.famille,
      ),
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
