// Préparer et nettoyer les données des scénarios e2e sur le Supabase distant.
//
// Tout passe par le `SupabaseClient` de la session du compte de test : la RLS
// s'applique comme dans l'app, et aucune clé secrète n'entre dans la suite. Ce
// que le compte ne peut pas supprimer (proches, journal, activités, photos) ne
// se crée pas dans un scénario.
//
// Tables et colonnes : supabase/migrations/20261205150000_domain_schema_and_rls.sql
// (care_recipients, tasks, activities, registrations) et
// 20261205233000_care_recipient_city.sql (care_recipients.city).
import 'package:supabase_flutter/supabase_flutter.dart';

/// Le début du titre de toute donnée créée par la suite : c'est ce que balaie
/// [sweepE2eTasks].
const e2eTitlePrefix = 'e2e-';

/// Le préfixe d'un lancement : `e2e-<aaaammjjhhmmss>-`, à l'heure locale.
/// Deux lancements à la même seconde partagent le préfixe ; le balayage les
/// nettoie de toute façon tous les deux.
String runPrefix({DateTime? now}) {
  final t = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${t.year.toString().padLeft(4, '0')}${two(t.month)}${two(t.day)}'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  return '$e2eTitlePrefix$stamp-';
}

/// L'id du proche nommé [fullName], parmi ceux que le compte voit.
/// Échoue si aucun ou plusieurs portent ce nom : le nettoyage doit viser juste.
Future<String> careRecipientIdByName(SupabaseClient client, String fullName) async {
  final rows = await client.from('care_recipients').select('id').eq('full_name', fullName);
  return _single(rows, 'proche', fullName);
}

/// L'id de l'activité dont le titre est [title]. Même règle : une et une seule.
Future<String> activityIdByTitle(SupabaseClient client, String title) async {
  final rows = await client.from('activities').select('id').eq('title', title);
  return _single(rows, 'activité', title);
}

String _single(List<Map<String, dynamic>> rows, String kind, String name) {
  if (rows.length != 1) {
    throw StateError(rows.isEmpty
        ? 'Le compte de test ne voit rien sous le nom « $name » ($kind). Vérifie les données du distant.'
        : 'Le compte de test voit ${rows.length} lignes sous le nom « $name » ($kind) : le nom doit être unique.');
  }
  return rows.single['id'] as String;
}

/// Supprime les tâches du proche dont le titre commence par `e2e-`, et rend
/// leur nombre. Le filtre sur le proche borne la suppression à ses tâches.
Future<int> sweepE2eTasks(SupabaseClient client, String careRecipientId) async {
  final deleted = await client
      .from('tasks')
      .delete()
      .eq('care_recipient_id', careRecipientId)
      .like('title', '$e2eTitlePrefix%')
      .select('id');
  return deleted.length;
}

/// Retire l'inscription du proche à l'activité, si elle existe. Une inscription
/// acceptée a créé une tâche d'accompagnement (trigger
/// `create_accompaniment_task`) dont le titre ne commence pas par `e2e-` : on la
/// supprime aussi, sinon elle resterait au planning.
Future<void> deleteRegistration(SupabaseClient client, String careRecipientId, String activityId) async {
  final row = await client
      .from('registrations')
      .select('id, task_id')
      .eq('care_recipient_id', careRecipientId)
      .eq('activity_id', activityId)
      .maybeSingle();
  if (row == null) return;
  await client.from('registrations').delete().eq('id', row['id'] as String);
  final taskId = row['task_id'] as String?;
  if (taskId != null) {
    await client.from('tasks').delete().eq('id', taskId).eq('care_recipient_id', careRecipientId);
  }
}

/// La ville et les centres d'intérêt d'un proche, relus avant qu'un scénario les change.
class CareRecipientSnapshot {
  const CareRecipientSnapshot({required this.id, required this.city, required this.interests});

  final String id;
  final String? city;
  final List<String> interests;
}

/// Relit la ville et les centres d'intérêt du proche [careRecipientId].
Future<CareRecipientSnapshot> snapshotCareRecipient(SupabaseClient client, String careRecipientId) async {
  final row = await client.from('care_recipients').select('city, interests').eq('id', careRecipientId).single();
  return CareRecipientSnapshot(
    id: careRecipientId,
    city: row['city'] as String?,
    interests: [for (final interest in (row['interests'] as List?) ?? const []) interest as String],
  );
}

/// Remet la ville et les centres d'intérêt relus par [snapshotCareRecipient].
/// Une mise à jour refusée par la RLS ne lève pas d'erreur, elle ne rend aucune
/// ligne : on le vérifie, pour ne pas laisser un proche modifié en silence.
Future<void> restoreCareRecipient(SupabaseClient client, CareRecipientSnapshot snapshot) async {
  final rows = await client
      .from('care_recipients')
      .update({'city': snapshot.city, 'interests': snapshot.interests})
      .eq('id', snapshot.id)
      .select('id');
  if (rows.isEmpty) {
    throw StateError('Le proche ${snapshot.id} n\'a pas pu être remis en état : la base a refusé la modification.');
  }
}
