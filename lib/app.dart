import 'package:flutter/material.dart';

import 'features/auth/index.dart';

class App extends StatelessWidget {
  const App({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vibe Coding Arena',
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
      home: AuthGate(controller: auth),
    );
  }
}
