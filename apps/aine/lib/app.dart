import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_circle/vca_circle.dart';

import 'home_page.dart';
import 'theme.dart';

class App extends StatelessWidget {
  const App({
    super.key,
    required this.auth,
    required this.getLinkedCareRecipient,
    required this.loadProposal,
    required this.answerProposal,
  });

  final AuthController auth;
  final GetLinkedCareRecipient getLinkedCareRecipient;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;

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
          loadProposal: loadProposal,
          answerProposal: answerProposal,
        ),
      ),
    );
  }
}
