import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient.dart';
import '../domain/entities/care_recipient_interests.dart';
import '../domain/usecases/accept_circle_invitation.dart';
import '../domain/usecases/create_care_recipient.dart';
import '../domain/usecases/create_elder_account.dart';
import '../domain/usecases/invite_to_circle.dart';
import '../domain/usecases/list_circle_members.dart';
import '../domain/usecases/list_my_care_recipients.dart';
import '../domain/usecases/update_care_recipient_city.dart';
import '../domain/usecases/update_care_recipient_interests.dart';
import 'care_recipient_city_section.dart';
import 'care_recipient_interests_field.dart';
import 'care_recipient_interests_section.dart';
import 'circle_invitation_section.dart';
import 'circle_members_section.dart';

/// Accueil du cercle : la liste de mes proches, les membres du cercle du proche
/// choisi et le formulaire pour en créer un.
class CirclePage extends StatefulWidget {
  const CirclePage({
    super.key,
    required this.onCareRecipientSelected,
    required this.listMyCareRecipients,
    required this.createCareRecipient,
    required this.listCircleMembers,
    this.currentProfileId,
    this.createElderAccount,
    this.updateCareRecipientCity,
    this.updateCareRecipientInterests,
    this.inviteToCircle,
    this.acceptCircleInvitation,
    this.invitationToken,
  });

  /// Prévient l'app quand une personne aidée est choisie, pour les onglets Planning et Activités.
  final ValueChanged<String?> onCareRecipientSelected;

  final ListMyCareRecipients listMyCareRecipients;
  final CreateCareRecipient createCareRecipient;
  final ListCircleMembers listCircleMembers;

  /// Le profil connecté, pour montrer à l'aidant principal le bouton du compte Aîné.
  final String? currentProfileId;
  final CreateElderAccount? createElderAccount;

  /// Sans elle, la ville du proche choisi ne se modifie pas depuis cet écran.
  final UpdateCareRecipientCity? updateCareRecipientCity;

  /// Sans elle, les centres d'intérêt du proche choisi ne se modifient pas depuis cet écran.
  final UpdateCareRecipientInterests? updateCareRecipientInterests;

  /// Sans elle, cet écran n'invite personne.
  final InviteToCircle? inviteToCircle;

  /// Accepte [invitationToken], le jeton du lien reçu par e-mail, à l'ouverture.
  final AcceptCircleInvitation? acceptCircleInvitation;
  final String? invitationToken;

  @override
  State<CirclePage> createState() => _CirclePageState();
}

class _CirclePageState extends State<CirclePage> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _interestDraft = TextEditingController();
  var _interests = <String>[];
  String? _interestError;

  /// Null pendant le chargement.
  Result<List<CareRecipient>>? _list;
  String? _selectedId;
  bool _submitting = false;
  String? _formError;

  /// Le résultat de l'acceptation du lien d'invitation, s'il y en a un.
  String? _invitationMessage;

  @override
  void initState() {
    super.initState();
    _acceptInvitation();
    _load();
  }

  Future<void> _acceptInvitation() async {
    final accept = widget.acceptCircleInvitation;
    final token = widget.invitationToken;
    if (accept == null || token == null || token.isEmpty) return;
    final res = await accept(token);
    if (!mounted) return;
    res.when(
      ok: (careRecipientId) {
        setState(() => _invitationMessage = 'Tu as rejoint le cercle.');
        _select(careRecipientId);
        _load();
      },
      err: (error) => setState(() => _invitationMessage = error.message),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _interestDraft.dispose();
    super.dispose();
  }

  /// Numéro du dernier chargement lancé : une réponse plus ancienne qui arrive
  /// après ne doit pas effacer la liste à jour.
  int _request = 0;

  Future<void> _load() async {
    final request = ++_request;
    final list = await widget.listMyCareRecipients();
    if (mounted && request == _request) setState(() => _list = list);
  }

  void _retry() {
    setState(() => _list = null);
    _load();
  }

  void _select(String id) {
    setState(() => _selectedId = id);
    widget.onCareRecipientSelected(id);
  }

  void _addInterest() {
    switch (addCareRecipientInterest(_interests, _interestDraft.text)) {
      case Ok(:final value):
        setState(() {
          _interests = value;
          _interestError = null;
        });
        _interestDraft.clear();
      case Err(:final error):
        setState(() => _interestError = error.message);
    }
  }

  Future<void> _create() async {
    final List<String> interests;
    switch (interestsWithDraft(_interests, _interestDraft.text)) {
      case Ok(:final value):
        interests = value;
      case Err(:final error):
        setState(() => _interestError = error.message);
        return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _interestError = null;
    });
    final res = await widget.createCareRecipient(fullName: _name.text, city: _city.text, interests: interests);
    if (!mounted) return;
    setState(() => _submitting = false);
    res.when(
      ok: (created) {
        _name.clear();
        _city.clear();
        _interestDraft.clear();
        setState(() => _interests = []);
        _select(created.id);
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text('Le cercle de ${created.fullName} est créé.')));
        _load();
      },
      err: (error) {
        setState(() => _formError = error.message);
        // Une création à moitié faite laisse un proche en base : la liste doit le
        // montrer, sinon on le recrée.
        if (error.code != AppErrorCode.validation) _load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_invitationMessage case final message?) ...[
          Semantics(liveRegion: true, child: Text(message)),
          const SizedBox(height: 16),
        ],
        Text('Mes proches', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        ..._listSection(),
        if (_selected() case final selected?) ...[
          if (widget.updateCareRecipientCity case final update?) ...[
            const SizedBox(height: 16),
            // Une clé par section : deux enfants du même ListView ne partagent
            // jamais une clé, sinon il les confond et recrée l'une d'elles.
            CareRecipientCitySection(
              key: ValueKey(('ville', selected.id)),
              careRecipient: selected,
              updateCareRecipientCity: update,
              onSaved: (_) => _load(),
            ),
          ],
          if (widget.updateCareRecipientInterests case final update?) ...[
            const SizedBox(height: 16),
            CareRecipientInterestsSection(
              key: ValueKey(('intérêts', selected.id)),
              careRecipient: selected,
              updateCareRecipientInterests: update,
              onSaved: (_) => _load(),
            ),
          ],
          const SizedBox(height: 24),
          CircleMembersSection(
            key: ValueKey(('membres', selected.id)),
            careRecipientId: selected.id,
            careRecipientName: selected.fullName,
            listCircleMembers: widget.listCircleMembers,
            currentProfileId: widget.currentProfileId,
            createElderAccount: widget.createElderAccount,
          ),
          if (widget.inviteToCircle case final invite?) ...[
            const SizedBox(height: 24),
            CircleInvitationSection(
              key: ValueKey(('invitation', selected.id)),
              careRecipientId: selected.id,
              careRecipientName: selected.fullName,
              inviteToCircle: invite,
            ),
          ],
        ],
        const SizedBox(height: 24),
        Text('Créer le cercle d\'un proche', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          enabled: !_submitting,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Nom de ton proche'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _city,
          enabled: !_submitting,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitting ? null : _create(),
          decoration: const InputDecoration(labelText: 'Ville de ton proche (facultatif)'),
        ),
        const SizedBox(height: 8),
        CareRecipientInterestsField(
          interests: _interests,
          draft: _interestDraft,
          enabled: !_submitting,
          error: _interestError,
          onAdd: _addInterest,
          onRemove: (interest) => setState(() => _interests = [..._interests]..remove(interest)),
        ),
        if (_formError case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _submitting ? null : _create,
          child: const Text('Créer le cercle'),
        ),
      ],
    );
  }

  /// Le proche choisi, s'il est dans la liste chargée.
  CareRecipient? _selected() => _list?.when(
        ok: (careRecipients) => careRecipients.where((c) => c.id == _selectedId).firstOrNull,
        err: (_) => null,
      );

  List<Widget> _listSection() {
    final list = _list;
    if (list == null) {
      return const [Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement de tes proches'))];
    }
    return list.when(
      ok: (careRecipients) => careRecipients.isEmpty
          ? const [Text("Tu n'as pas encore de proche. Crée son cercle ci-dessous.")]
          : [
              for (final c in careRecipients)
                ListTile(
                  title: Text(c.fullName),
                  subtitle: c.city == null ? null : Text(c.city!),
                  selected: c.id == _selectedId,
                  trailing: c.id == _selectedId ? const Icon(Icons.check) : null,
                  onTap: () => _select(c.id),
                ),
            ],
      err: (error) => [
        Semantics(liveRegion: true, child: Text(error.message)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: _retry,child: const Text('Réessayer')),
        ),
      ],
    );
  }
}
