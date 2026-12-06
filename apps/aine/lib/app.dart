import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_messages/vca_messages.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_subscription/vca_subscription.dart';

import 'app_logo.dart';
import 'document_picker.dart';
import 'home_page.dart';
import 'latest_monthly_recap_card.dart';
import 'open_recap_url.dart';
import 'sos/place_sos_call.dart';
import 'sos/sos_contact.dart';
import 'speech.dart';

TextStyle? _rehausserStyle(TextStyle? style, double minimum) {
  if (style == null) return null;
  final size = style.fontSize;
  return style.copyWith(
    fontSize: size == null ? minimum : math.max(size, minimum),
  );
}

/// Relève chaque style de texte à [minimum] px s'il était plus petit.
TextTheme _auMoins(TextTheme base, double minimum) {
  TextStyle? maj(TextStyle? s) => _rehausserStyle(s, minimum);
  return base.copyWith(
    displayLarge: maj(base.displayLarge),
    displayMedium: maj(base.displayMedium),
    displaySmall: maj(base.displaySmall),
    headlineLarge: maj(base.headlineLarge),
    headlineMedium: maj(base.headlineMedium),
    headlineSmall: maj(base.headlineSmall),
    titleLarge: maj(base.titleLarge),
    titleMedium: maj(base.titleMedium),
    titleSmall: maj(base.titleSmall),
    bodyLarge: maj(base.bodyLarge),
    bodyMedium: maj(base.bodyMedium),
    bodySmall: maj(base.bodySmall),
    labelLarge: maj(base.labelLarge),
    labelMedium: maj(base.labelMedium),
    labelSmall: maj(base.labelSmall),
  );
}

ThemeData _themeAine({SimoneThemeMode mode = SimoneThemeMode.clair}) {
  final base = buildSimoneTheme(mode: mode, taille: SimoneTaille.senior);
  return base.copyWith(
    textTheme: _auMoins(base.textTheme, SimoneTaille.senior.corps),
  );
}

class App extends StatelessWidget {
  const App({
    super.key,
    required this.auth,
    required this.getLinkedCareRecipient,
    required this.getDailyRecap,
    required this.speech,
    required this.loadProposal,
    required this.answerProposal,
    required this.listUpcomingVisits,
    this.listTodayAgenda,
    this.cancelVisit,
    required this.loadElderJournal,
    required this.getSosContact,
    required this.placeSosCall,
    required this.listMonthlyRecaps,
    required this.getRecapDownloadUrl,
    required this.subscription,
    required this.messages,
    this.openPdf = openRecapUrl,
    this.extractDocumentText,
    this.pickDocument,
  });

  final AuthController auth;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;
  final ListUpcomingVisits listUpcomingVisits;

  /// Ce qui est prévu aujourd'hui, lu par le récap vocal. Absent : le récap ne
  /// lit que les nouvelles.
  final ListTodayAgenda? listTodayAgenda;

  /// Absent : les visites restent en lecture seule.
  final CancelVisit? cancelVisit;
  final LoadElderJournal loadElderJournal;
  final GetSosContact getSosContact;
  final PlaceSosCall placeSosCall;
  final ListMonthlyRecaps listMonthlyRecaps;
  final GetRecapDownloadUrl getRecapDownloadUrl;

  /// L'abonnement de la personne aidée : sans accès actif, l'accueil laisse la
  /// place à l'écran de l'abonnement, en variante Aîné.
  final SubscriptionFeature subscription;

  /// Le fil du cercle, lu et écrit dans l'onglet Messages.
  final MessagesFeature messages;

  /// Ouvre l'adresse signée du PDF du Carnet du mois. Un faux la remplace dans
  /// les tests.
  final OpenRecapUrl openPdf;

  /// Lecture d'un document photographié : absente tant que le service OCR
  /// n'est pas configuré, et alors l'accueil n'en parle pas.
  final ExtractTextFromImage? extractDocumentText;
  final PickDocumentImage? pickDocument;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mon espace',
      // Gabarit senior du design system relevé à 26 px minimum pour tous les
      // styles : aucun texte de l'app Aîné ne doit tomber sous 26 px à 100 %.
      // Un réglage système plus grand s'ajoute par-dessus.
      theme: _themeAine(),
      darkTheme: _themeAine(mode: SimoneThemeMode.sombre),
      home: AuthGate(
        controller: auth,
        // Pas d'inscription ici : c'est la famille qui crée le compte Aîné.
        showSignUp: false,
        brand: const AuthBrand(name: 'Mon espace', logo: AppLogo()),
        homeBuilder: (context, controller) => HomePage(
          controller: controller,
          getLinkedCareRecipient: getLinkedCareRecipient,
          getDailyRecap: getDailyRecap,
          speech: speech,
          loadProposal: loadProposal,
          answerProposal: answerProposal,
          listUpcomingVisits: listUpcomingVisits,
          listTodayAgenda: listTodayAgenda,
          cancelVisit: cancelVisit,
          loadElderJournal: loadElderJournal,
          getSosContact: getSosContact,
          placeSosCall: placeSosCall,
          listMonthlyRecaps: listMonthlyRecaps,
          getRecapDownloadUrl: getRecapDownloadUrl,
          subscription: subscription,
          openPdf: openPdf,
          messages: messages,
          extractDocumentText: extractDocumentText,
          pickDocument: pickDocument,
        ),
      ),
    );
  }
}
