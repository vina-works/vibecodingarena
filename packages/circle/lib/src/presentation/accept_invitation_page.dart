import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/invitation_preview.dart';
import '../domain/usecases/accept_circle_invitation.dart';
import '../domain/usecases/preview_circle_invitation.dart';

/// L'écran ouvert par un lien d'invitation : qui invite, chez qui, et le bouton
/// « Rejoindre le cercle ».
class AcceptInvitationPage extends StatefulWidget {
  const AcceptInvitationPage({
    super.key,
    required this.token,
    required this.previewCircleInvitation,
    required this.acceptCircleInvitation,
    required this.onDone,
  });

  final String token;
  final PreviewCircleInvitation previewCircleInvitation;
  final AcceptCircleInvitation acceptCircleInvitation;

  /// Appelée avec la personne aidée dont la personne vient de rejoindre le cercle.
  final ValueChanged<String> onDone;

  @override
  State<AcceptInvitationPage> createState() => _AcceptInvitationPageState();
}

class _AcceptInvitationPageState extends State<AcceptInvitationPage> {
  /// Null pendant le chargement.
  Result<InvitationPreview>? _preview;

  /// Le statut rendu par l'acceptation, qui remplace celui de l'aperçu.
  InvitationStatus? _outcome;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preview = await widget.previewCircleInvitation(token: widget.token);
    if (mounted) setState(() => _preview = preview);
  }

  void _retry() {
    setState(() => _preview = null);
    _load();
  }

  Future<void> _join() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final res = await widget.acceptCircleInvitation(token: widget.token);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      res.when(ok: (outcome) => _outcome = outcome.status, err: (error) => _error = error.message);
    });
    if (res case Ok(value: AcceptInvitationOutcome(status: InvitationStatus.joined, :final careRecipientId?))) {
      widget.onDone(careRecipientId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invitation au cercle')),
      body: ListView(padding: const EdgeInsets.all(16), children: _content(context)),
    );
  }

  List<Widget> _content(BuildContext context) {
    final preview = _preview;
    if (preview == null) {
      return const [Center(child: CircularProgressIndicator(semanticsLabel: "Chargement de l'invitation"))];
    }
    return preview.when(
      ok: (p) => switch (_outcome ?? p.status) {
        InvitationStatus.valid => [
            Text(
              "${p.inviterName ?? 'Un proche'} t'invite à rejoindre le cercle de ${p.careRecipientName ?? 'ton proche'}",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _submitting ? null : _join, child: const Text('Rejoindre le cercle')),
          ],
        final status => [
            Semantics(liveRegion: true, child: Text(invitationStatusMessage(status, p.careRecipientName))),
          ],
      },
      err: (error) => [
        Semantics(liveRegion: true, child: Text(error.message)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _retry, child: const Text('Réessayer')),
        ),
      ],
    );
  }
}

/// Ce que l'écran dit d'un lien qui ne propose plus de rejoindre le cercle.
String invitationStatusMessage(InvitationStatus status, String? careRecipientName) => switch (status) {
      InvitationStatus.joined => 'Tu fais maintenant partie du cercle de ${careRecipientName ?? 'ton proche'}',
      InvitationStatus.alreadyMember => 'Tu fais déjà partie de ce cercle.',
      InvitationStatus.expired => "Ce lien a expiré. Demande un nouveau lien à la personne qui t'a invité.",
      InvitationStatus.used => 'Ce lien a déjà servi.',
      InvitationStatus.revoked => 'Cette invitation a été annulée.',
      InvitationStatus.unknown || InvitationStatus.valid => "Ce lien d'invitation n'est pas valide.",
    };
