import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_mobile/app.dart';
import 'package:vca_mobile/recap_opener.dart';
import 'package:vca_mobile/shell.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';
import 'package:vca_tasks/vca_tasks.dart';

import 'e2e_config.dart';

// Ce fichier recopie le câblage de lib/main.dart, qu'on ne peut pas appeler tel quel :
// main() lance runApp et ne laisse pas remplacer la dictée. Toute feature ajoutée ou
// recâblée dans main.dart doit l'être ici aussi, sinon la suite teste une autre app.

Future<void>? _supabaseReady;

/// Ouvre le client Supabase sur la pile distante, une seule fois pour tout le fichier :
/// un second `Supabase.initialize` dans le même processus serait refusé.
Future<void> initE2eSupabase() => _supabaseReady ??= Supabase.initialize(
      url: E2eConfig.supabaseUrl,
      publishableKey: E2eConfig.supabasePublishableKey,
    ).then((_) {});

/// Construit l'app comme main.dart, branchée sur la pile distante.
///
/// [dictation] remplace la feature dictée, par exemple pour simuler le micro.
/// Sans lui, la dictée est câblée comme dans main.dart.
Future<Widget> buildE2eApp({
  DictationFeature Function(SupabaseClient client, CreateTask createTask)? dictation,
}) async {
  await initE2eSupabase();
  final client = Supabase.instance.client;
  final auth = AuthController(composeAuth(client, redirectTo: _redirectUrl()));
  await auth.init();
  final tasks = TasksFeature(client);
  final makeDictation = dictation ??
      (SupabaseClient client, CreateTask createTask) =>
          DictationFeature(client, createTask: createTask);
  return App(
    auth: auth,
    features: FamilyFeatures(
      circle: CircleFeature(client),
      tasks: tasks,
      activities: ActivitiesFeature(client),
      journal: JournalFeature(client),
      subscription: SubscriptionFeature(client),
      dictation: makeDictation(client, tasks.createTask),
      recap: composeRecap(client),
      openRecapUrl: openRecapInBrowser,
    ),
  );
}

/// Même règle que `_redirectUrl` de main.dart.
String? _redirectUrl() {
  if (Env.siteUrl.isNotEmpty) return Env.siteUrl;
  return kIsWeb ? Uri.base.origin : null;
}
