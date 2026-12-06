import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

import 'app.dart';
import 'document_read_page.dart';
import 'sos/call_platform.dart';
import 'sos/place_sos_call.dart';
import 'sos/sos_contact.dart';
import 'speech.dart';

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

  final auth = AuthController(
    composeAuth(Supabase.instance.client, redirectTo: _redirectUrl()),
  );
  await auth.init();
  final proposal = composeProposal(Supabase.instance.client);
  final ocr = Env.isOcrConfigured
      ? OcrController(composeOcr(baseUrl: Env.ocrApiUrl, apiKey: Env.ocrApiKey))
      : null;

  runApp(
    App(
      auth: auth,
      getLinkedCareRecipient: composeGetLinkedCareRecipient(
        Supabase.instance.client,
      ),
      getDailyRecap: composeGetDailyRecap(Supabase.instance.client),
      speech: FlutterTtsSpeechSynthesizer(),
      loadProposal: proposal.loadProposal,
      answerProposal: proposal.answerProposal,
      loadElderJournal: composeLoadElderJournal(Supabase.instance.client),
      getSosContact: () => fetchSosContact(Supabase.instance.client),
      placeSosCall: makePlaceSosCall(
        platform: const MethodChannelCallPlatform(),
      ),
      documentPage: ocr == null
          ? null
          : (context) => DocumentReadPage(
              controller: ocr,
              pickImage: _pickDocumentImage,
            ),
    ),
  );
}

Future<OcrImageInput?> _pickDocumentImage() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 2400,
    imageQuality: 88,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return OcrImageInput(
    bytes: bytes,
    fileName: file.name,
    contentType: file.mimeType ?? _contentTypeOf(file.name),
  );
}

String _contentTypeOf(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  return 'image/jpeg';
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
