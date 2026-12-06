import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dictation/vca_dictation.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_notifications/vca_notifications.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_organizations/vca_organizations.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

import 'app.dart';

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

  final supabaseClient = Supabase.instance.client;
  final auth = AuthController(
    composeAuth(supabaseClient, redirectTo: _redirectUrl()),
  );
  final organizations = OrganizationController(
    composeOrganizations(supabaseClient),
  );
  final activities = ActivitiesController(composeActivities(supabaseClient));
  final notifications = NotificationsController(
    composeNotifications(supabaseClient),
  );
  final journal = EhpadJournalController(composeJournal(supabaseClient));
  final recap = RecapController(composeRecap(supabaseClient));
  final ocr = Env.isOcrConfigured
      ? OcrController(
          composeOcr(
            baseUrl: Env.ocrApiUrl,
            supabaseClient: supabaseClient,
          ),
        )
      : null;
  final dictation = Env.isSttConfigured
      ? composeTextDictation(supabaseClient)
      : null;
  final myPhone = composeMyPhone(supabaseClient);

  await auth.init();
  runApp(
    WebApp(
      auth: auth,
      organizations: organizations,
      activities: activities,
      notifications: notifications,
      journal: journal,
      recap: recap,
      ocr: ocr,
      dictation: dictation,
      myPhone: myPhone,
    ),
    ),
  );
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
