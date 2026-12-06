import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/presentation/week_page.dart';
import 'package:vca_tasks/vca_tasks.dart';

void main() {
  // Créé hors de testWidgets : le client Supabase laisserait un minuteur dans sa zone.
  final feature = TasksFeature(SupabaseClient('https://example.test', 'cle-publishable-de-test'));

  test("l'Accueil filtre en base avant que l'historique ne remplisse la réponse", () async {
    Uri? query;
    final client = SupabaseClient(
      'https://example.test',
      'cle-publishable-de-test',
      httpClient: MockClient((request) async {
        query = request.url;
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final page = TasksFeature(client).weekPage(careRecipientId: 'proche-1') as WeekPage;
    final result = await page.listWeekTasks(
      careRecipientId: page.careRecipientId,
      now: DateTime(2026, 12, 5, 15),
    );

    expect(result, isA<Ok>());
    expect(query!.queryParameters['care_recipient_id'], 'eq.proche-1');
    expect(query!.queryParameters['status'], 'neq.fait');
    expect(query!.queryParametersAll['due_at'], [
      'gte.${DateTime(2026, 12, 5).toUtc().toIso8601String()}',
      'lt.${DateTime(2026, 12, 12).toUtc().toIso8601String()}',
    ]);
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
