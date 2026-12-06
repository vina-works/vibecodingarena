import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'e2e_config.dart';

final _signOut = find.byTooltip('Se déconnecter');
final _signInButton = find.widgetWithText(FilledButton, 'Se connecter');

/// Ouvre une session pour [account] dans l'app déjà affichée par `buildE2eApp`.
///
/// Si la session ouverte est déjà la sienne, rien ne se passe : GoTrue limite le nombre
/// de connexions, d'où une seule connexion par fichier et par compte. Sinon, on ferme
/// l'éventuelle session d'un autre compte et on passe par l'écran de connexion.
Future<void> ensureSignedIn(WidgetTester tester, E2eAccount account) async {
  await _pumpUntil(tester, () => _signOut.evaluate().isNotEmpty || _signInButton.evaluate().isNotEmpty,
      'ni l\'écran de connexion ni l\'accueil ne se sont affichés');

  final current = Supabase.instance.client.auth.currentUser;
  if (current?.email?.toLowerCase() == account.email.toLowerCase() &&
      _signOut.evaluate().isNotEmpty) {
    return;
  }

  if (_signOut.evaluate().isNotEmpty) {
    await tester.tap(_signOut);
    await _pumpUntil(tester, () => _signInButton.evaluate().isNotEmpty,
        'l\'écran de connexion ne revient pas après la déconnexion');
  }

  await tester.enterText(find.widgetWithText(TextField, 'E-mail'), account.email);
  await tester.enterText(find.widgetWithText(TextField, 'Mot de passe'), account.password);
  await tester.tap(_signInButton);
  await _pumpUntil(tester, () => _signOut.evaluate().isNotEmpty,
      'la connexion du compte « ${account.name} » n\'a pas abouti');
}

/// Attend par petits pas plutôt que `pumpAndSettle`, qui ne rend jamais la main tant
/// qu'un indicateur de chargement tourne.
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done,
  String failure, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) {
      fail('Au bout de ${timeout.inSeconds} s, $failure.');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}
