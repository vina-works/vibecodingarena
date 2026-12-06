import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_subscription/vca_subscription.dart';

import 'document_picker.dart';
import 'home_page.dart';
import 'latest_monthly_recap_card.dart';
import 'open_recap_url.dart';
import 'sos/place_sos_call.dart';
import 'sos/sos_contact.dart';
import 'speech.dart';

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
    required this.loadElderJournal,
    required this.getSosContact,
    required this.placeSosCall,
    required this.listMonthlyRecaps,
    required this.getRecapDownloadUrl,
    required this.subscription,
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
  final LoadElderJournal loadElderJournal;
  final GetSosContact getSosContact;
  final PlaceSosCall placeSosCall;
  final ListMonthlyRecaps listMonthlyRecaps;
  final GetRecapDownloadUrl getRecapDownloadUrl;

  /// L'abonnement de la personne aidée : sans accès actif, l'accueil laisse la
  /// place à l'écran de l'abonnement, en variante Aîné.
  final SubscriptionFeature subscription;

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
      // Gabarit senior du design system : texte de 26 px et boutons de 84 px
      // dès le départ, sans agrandir tout l'écran. Un réglage système plus
      // grand s'ajoute par-dessus.
      theme: buildSimoneTheme(taille: SimoneTaille.senior),
      darkTheme: buildSimoneTheme(
        mode: SimoneThemeMode.sombre,
        taille: SimoneTaille.senior,
      ),
      home: AuthGate(
        controller: auth,
        // Pas d'inscription ici : c'est la famille qui crée le compte Aîné.
        showSignUp: false,
        homeBuilder: (context, controller) => HomePage(
          controller: controller,
          getLinkedCareRecipient: getLinkedCareRecipient,
          getDailyRecap: getDailyRecap,
          speech: speech,
          loadProposal: loadProposal,
          answerProposal: answerProposal,
          listUpcomingVisits: listUpcomingVisits,
          loadElderJournal: loadElderJournal,
          getSosContact: getSosContact,
          placeSosCall: placeSosCall,
          listMonthlyRecaps: listMonthlyRecaps,
          getRecapDownloadUrl: getRecapDownloadUrl,
          subscription: subscription,
          openPdf: openPdf,
          extractDocumentText: extractDocumentText,
          pickDocument: pickDocument,
        ),
      ),
    );
  }
}