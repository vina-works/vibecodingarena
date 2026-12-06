import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_subscription/vca_subscription.dart';
import 'package:vca_tasks/vca_tasks.dart';

import 'app.dart';
import 'document_picker.dart';
import 'recap_opener.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    runApp(const _MissingConfig());
    return;
  }

  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
  );

  final client = Supabase.instance.client;
  final auth = AuthController(composeAuth(client, redirectTo: _redirectUrl()));
  await auth.init();
  final tasks = TasksFeature(client);
  final ocr = Env.isOcrConfigured
      ? OcrController(
          composeOcr(baseUrl: Env.ocrApiUrl, supabaseClient: client),
        )
      : null;
  runApp(App(
    auth: auth,
    features: FamilyFeatures(
      circle: CircleFeature(client),
      tasks: tasks,
      activities: ActivitiesFeature(client),
      journal: JournalFeature(client),
      subscription: SubscriptionFeature(client),
      dictation: DictationFeature(
        client,
        createTask: tasks.createTask,
        ocrController: ocr,
        pickDocument: ocr == null ? null : (source) => pickDocumentImage(source),
      ),
      recap: composeRecap(client),
      openRecapUrl: openRecapInBrowser,
      messages: composeMessages(client),
    ),
  ));
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Configuration manquante : lance avec '
              '--dart-define=SUPABASE_URL=... et --dart-define=SUPABASE_PUBLISHABLE_KEY=...',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

/// Où le lien de récupération ramène l'utilisateur.
String? _redirectUrl() {
  if (Env.siteUrl.isNotEmpty) return Env.siteUrl;
  return kIsWeb ? Uri.base.origin : null;
}
