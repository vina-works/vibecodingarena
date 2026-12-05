import 'package:flutter/material.dart';

import 'auth_controller.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.controller});

  final AuthController controller;

  @override
  Widget build(BuildContext context) {
    final profile = controller.profile!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vibe Coding Arena'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            onPressed: controller.busy ? null : controller.signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: Text(
          'Bienvenue ${profile.displayName ?? profile.email} (${profile.role.name})',
        ),
      ),
    );
  }
}
