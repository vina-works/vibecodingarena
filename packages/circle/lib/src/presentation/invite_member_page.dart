import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../domain/entities/circle_invitation.dart';
import '../domain/entities/invitation_link.dart';
import '../domain/usecases/create_circle_invitation.dart';

/// Inviter quelqu'un dans le cercle : son adresse e-mail, puis le lien d'invitation
/// à lui transmettre, en texte ou en QR code.
class InviteMemberPage extends StatefulWidget {
  const InviteMemberPage({
    super.key,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.createCircleInvitation,
    required this.linkBase,
  });

  final String careRecipientId;
  final String careRecipientName;
  final CreateCircleInvitation createCircleInvitation;

  /// L'adresse du site, devant `/invitation?token=...`.
  final Uri linkBase;

  @override
  State<InviteMemberPage> createState() => _InviteMemberPageState();
}

class _InviteMemberPageState extends State<InviteMemberPage> {
  final _email = TextEditingController();
  bool _submitting = false;
  String? _error;

  /// L'invitation créée : le jeton n'existe qu'ici, la base ne peut plus le redonner.
  CreatedCircleInvitation? _created;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await widget.createCircleInvitation(careRecipientId: widget.careRecipientId, email: _email.text);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      res.when(ok: (created) => _created = created, err: (error) => _error = error.message);
    });
  }

  Future<void> _copy(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lien copié.')));
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return Scaffold(
      appBar: AppBar(title: Text('Inviter dans le cercle de ${widget.careRecipientName}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: created == null ? _form(context) : _link(invitationLink(widget.linkBase, created.token), created),
      ),
    );
  }

  List<Widget> _form(BuildContext context) => [
        TextField(
          controller: _email,
          enabled: !_submitting,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          onSubmitted: (_) => _submitting ? null : _create(),
          decoration: const InputDecoration(labelText: 'Adresse e-mail de la personne à inviter'),
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _submitting ? null : _create, child: const Text('Créer le lien')),
      ];

  List<Widget> _link(Uri link, CreatedCircleInvitation created) => [
        const Text('Transmets ce lien à la personne invitée, ou fais-lui scanner le QR code.'),
        const SizedBox(height: 12),
        SelectableText('$link'),
        const SizedBox(height: 12),
        Center(
          child: RepaintBoundary(
            child: QrImageView(
              data: '$link',
              size: 200,
              backgroundColor: Colors.white,
              semanticsLabel: "QR code du lien d'invitation",
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('Ce lien sert une seule fois et expire le ${_date(created.expiresAt)}.'),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copier le lien'),
          onPressed: () => _copy('$link'),
        ),
      ];
}

/// La date au format jj/mm/aaaa, dans le fuseau du téléphone.
String _date(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year}';
}
