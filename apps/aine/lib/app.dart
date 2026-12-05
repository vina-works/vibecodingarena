import 'package:flutter/material.dart';
import 'package:vca_auth/vca_auth.dart';

import 'home_page.dart';
import 'theme.dart';

class App extends StatelessWidget {
  const App({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mon espace',
      theme: readableTheme(),
      builder: (context, child) => ReadableTextScale(child: child!),
      home: AuthGate(
        controller: auth,
        homeBuilder: (context, controller) => HomePage(controller: controller),
      ),
    );
  }
}
