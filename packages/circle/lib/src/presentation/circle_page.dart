import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient.dart';
import '../domain/entities/care_recipient_interests.dart';
import '../domain/usecases/create_care_recipient.dart';
import '../domain/usecases/create_circle_invitation.dart';
import '../domain/usecases/create_elder_account.dart';
import '../domain/usecases/list_circle_members.dart';
import '../domain/usecases/list_my_care_recipients.dart';
import '../domain/usecases/list_pending_invitations.dart';
import '../domain/usecases/revoke_circle_invitation.dart';
import '../domain/usecases/update_care_recipient_city.dart';
import '../domain/usecases/update_care_recipient_interests.dart';
import 'care_recipient_city_section.dart';
import 'care_recipient_interests_field.dart';
import 'care_recipient_interests_section.dart';
import 'circle_members_section.dart';
import 'sos_phone_section.dart';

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
    this.listPendingInvitations,
    this.revokeCircleInvitation,
    this.sosPhone,
    this.createCircleInvitation,
    this.invitationLinkBase,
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

  /// Transmises à la section des membres : voir [CircleMembersSection].
  final ListPendingInvitations? listPendingInvitations;
  final RevokeCircleInvitation? revokeCircleInvitation;
  final CreateCircleInvitation? createCircleInvitation;
  final Uri? invitationLinkBase;

  /// Sans lui, le réglage du bouton SOS ne s'affiche pas.
  final SosPhoneAccess? sosPhone;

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

  @override
  void initState() {
    super.initState();
    _load();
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
    if (!mounted || request != _request) return;
    setState(() => _list = list);
    // Un seul proche : inutile de le faire choisir, surtout après un rechargement
    // de la page, qui oublie le choix d'avant.
    if (_selectedId != null) return;
    final careRecipients = list.when(ok: (l) => l, err: (_) => const <CareRecipient>[]);
    if (careRecipients.length == 1) _select(careRecipients.single.id);
  }

  void _retry() {
    setState(() => _list = null);
    _load();
  }

  void _select(String id) {
    setState(() => _selectedId = id);
    widget.onCareRecipientSelected(id);
  }

  /// L'erreur parlait de la saisie d'avant : on la retire dès qu'on retape.
  void _clearFormError() {
    if (_formError != null) setState(() => _formError = null);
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
            hasElderAccount: selected.hasElderAccount,
            onElderAccountCreated: _load,
            listPendingInvitations: widget.listPendingInvitations,
            revokeCircleInvitation: widget.revokeCircleInvitation,
            createCircleInvitation: widget.createCircleInvitation,
            invitationLinkBase: widget.invitationLinkBase,
          ),
          if (widget.sosPhone case final sosPhone?) ...[
            const SizedBox(height: 24),
            SosPhoneSection(
              key: ValueKey(('sos', selected.id)),
              careRecipientId: selected.id,
              careRecipientName: selected.fullName,
              access: sosPhone,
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
          onChanged: (_) => _clearFormError(),
          decoration: const InputDecoration(labelText: 'Nom de ton proche'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _city,
          enabled: !_submitting,
          textInputAction: TextInputAction.done,
          onChanged: (_) => _clearFormError(),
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
          // Comme dans la section : l'erreur parlait de la liste d'avant.
          onRemove: (interest) => setState(() {
            _interests = [..._interests]..remove(interest);
            _interestError = null;
          }),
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
