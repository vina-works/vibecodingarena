import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';
import 'package:vca_journal/vca_journal.dart';

import 'home_page.dart';
import 'sos/place_sos_call.dart';
import 'sos/sos_contact.dart';
import 'speech.dart';
import 'theme.dart';

class App extends StatelessWidget {
  const App({
    super.key,
    required this.auth,
    required this.getLinkedCareRecipient,
    required this.getDailyRecap,
    required this.speech,
    required this.loadProposal,
    required this.answerProposal,
    required this.loadElderJournal,
    required this.getSosContact,
    required this.placeSosCall,
    this.documentPage,
  });

  final AuthController auth;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;
  final LoadElderJournal loadElderJournal;
  final GetSosContact getSosContact;
  final PlaceSosCall placeSosCall;
  final WidgetBuilder? documentPage;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mon espace',
      theme: readableTheme(),
      builder: (context, child) => ReadableTextScale(child: child!),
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
          loadElderJournal: loadElderJournal,
          getSosContact: getSosContact,
          placeSosCall: placeSosCall,
          documentPage: documentPage,
        ),
      ),
    );
  }
}
