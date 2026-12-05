import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/presentation/activities_page.dart';

// Test de fumée du squelette : à remplacer par les tests de la feature.
void main() {
  testWidgets("la page de la feature s'affiche", (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ActivitiesPage(careRecipientId: 'proche-1'))));
    expect(find.text('Les activités arrivent ici.'), findsOneWidget);
  });
}
