import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';

// Test de fumée du squelette : à remplacer par les tests de la feature.
void main() {
  testWidgets("la page de la feature s'affiche", (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CirclePage(onCareRecipientSelected: (_) {}))));
    expect(find.text('Le cercle familial arrive ici.'), findsOneWidget);
  });
}
