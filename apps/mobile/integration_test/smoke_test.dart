// Test de fumée de la suite e2e : l'app démarre sur la pile distante, le compte principal
// se connecte par l'écran, voit ses proches, puis se déconnecte.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/boot.dart';
import 'support/e2e_config.dart';
import 'support/session.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('le compte principal se connecte, voit ses proches et se déconnecte',
      (tester) async {
    await tester.pumpWidget(await buildE2eApp());

    // Le navigateur de flutter drive part d'un profil vierge : aucune session ouverte.
    await _waitFor(tester, find.widgetWithText(FilledButton, 'Se connecter'));
    expect(find.text('Connexion'), findsOneWidget);

    final principal = E2eConfig.principal;
    await ensureSignedIn(tester, principal);
    expect(Supabase.instance.client.auth.currentUser?.email?.toLowerCase(),
        principal.email.toLowerCase());

    await _waitFor(tester, find.text('Mes proches'));
    await _waitFor(tester, find.text(E2eConfig.careRecipient));

    // Session déjà ouverte pour ce compte : pas de reconnexion, donc le même jeton.
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    expect(token, isNotNull);
    await ensureSignedIn(tester, principal);
    expect(Supabase.instance.client.auth.currentSession?.accessToken, token);

    await tester.tap(find.byTooltip('Se déconnecter'));
    await _waitFor(tester, find.text('Connexion'));
    expect(Supabase.instance.client.auth.currentUser, isNull);
  });
}

/// Attente bornée, sans `pumpAndSettle` (les indicateurs de chargement tournent sans fin).
Future<void> _waitFor(WidgetTester tester, Finder finder,
    {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Au bout de ${timeout.inSeconds} s : $finder introuvable.');
    await tester.pump(const Duration(milliseconds: 100));
  }
}
