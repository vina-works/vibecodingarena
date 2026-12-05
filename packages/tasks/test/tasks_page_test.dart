import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/presentation/tasks_page.dart';

// Test de fumée du squelette : à remplacer par les tests de la feature.
void main() {
  testWidgets("la page de la feature s'affiche", (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TasksPage(careRecipientId: 'proche-1'))));
    expect(find.text('Le planning arrive ici.'), findsOneWidget);
  });
}
