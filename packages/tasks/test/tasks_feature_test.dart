import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';

void main() {
  // Créé hors de testWidgets : le client Supabase laisserait un minuteur dans sa zone.
  final feature = TasksFeature(SupabaseClient('https://example.test', 'cle-publishable-de-test'));

  test("TasksFeature.weekPage construit l'onglet Accueil, sans appeler la base", () {
    // Pas de pumpWidget : la page chargerait les tâches, donc toucherait le réseau.
    expect(feature.weekPage(careRecipientId: 'proche-1').runtimeType.toString(), 'WeekPage');
  });

  test("TasksFeature.createTask est l'ajout d'une tâche, joignable par l'API publique", () async {
    // Le client n'appelle jamais le réseau ici : sans session, l'ajout est refusé avant.
    final CreateTask createTask = feature.createTask;

    final result = await createTask(
        careRecipientId: 'proche-1', title: 'Taxi', type: TaskType.depense, amount: 12);

    expect((result as Err).error.code, AppErrorCode.unauthenticated);
  });
}
