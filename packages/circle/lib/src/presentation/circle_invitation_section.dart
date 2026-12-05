import 'package:flutter/material.dart';

import '../domain/usecases/invite_to_circle.dart';

/// Inviter un proche dans le cercle de la personne aidée choisie, par e-mail.
class CircleInvitationSection extends StatefulWidget {
  const CircleInvitationSection({
    super.key,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.inviteToCircle,
  });

  final String careRecipientId;
  final String careRecipientName;
  final InviteToCircle inviteToCircle;

  @override
  State<CircleInvitationSection> createState() => _CircleInvitationSectionState();
}

class _CircleInvitationSectionState extends State<CircleInvitationSection> {
  final _email = TextEditingController();
  bool _sending = false;
  String? _error;
  String? _sent;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
      _sent = null;
    });
    final address = _email.text.trim();
    final res = await widget.inviteToCircle(careRecipientId: widget.careRecipientId, email: address);
    if (!mounted) return;
    setState(() {
      _sending = false;
      res.when(
        ok: (_) {
          _sent = 'Invitation envoyée à $address.';
          _email.clear();
        },
        err: (error) => _error = error.message,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final feedback = _error ?? _sent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Inviter un proche dans le cercle de ${widget.careRecipientName}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        const Text("Il reçoit un lien par e-mail, valable 7 jours. Il rejoint le cercle avec cette adresse."),
        const SizedBox(height: 8),
        TextField(
          controller: _email,
          enabled: !_sending,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _sending ? null : _send(),
          decoration: const InputDecoration(labelText: 'Adresse e-mail du proche à inviter'),
        ),
        if (feedback != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(feedback, style: _error == null ? null : TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(onPressed: _sending ? null : _send, child: const Text("Envoyer l'invitation")),
        ),
      ],
    );
  }
}
