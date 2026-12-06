import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';

void main() {
  // Créé hors de testWidgets : le client Supabase laisserait un minuteur dans sa zone.
  final feature = TasksFeature(SupabaseClient('https://example.test', 'cle-publishable-de-test'));

  testWidgets("TasksFeature.weekPage ouvre l'onglet Accueil sur la semaine", (tester) async {
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: feature.weekPage(careRecipientId: 'proche-1'))));

    expect(find.bySemanticsLabel('Chargement de la semaine'), findsOneWidget);
  });

  test("TasksFeature.createTask est l'ajout d'une tâche, joignable par l'API publique", () async {
    // Le client n'appelle jamais le réseau ici : sans session, l'ajout est refusé avant.
    final CreateTask createTask = feature.createTask;

    final result = await createTask(
        careRecipientId: 'proche-1', title: 'Taxi', type: TaskType.depense, amount: 12);

    expect((result as Err).error.code, AppErrorCode.unauthenticated);
  });

  testWidgets("TasksFeature.equityPage ouvre l'onglet Équité, et sans session invite à se reconnecter",
      (tester) async {
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: feature.equityPage(careRecipientId: 'proche-1'))));
    await tester.pumpAndSettle();

    expect(find.text("Reconnecte-toi pour voir le compteur d'équité."), findsOneWidget);
  });
}
