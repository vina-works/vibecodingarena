import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/care_recipient.dart';
import '../domain/usecases/create_care_recipient.dart';
import '../domain/usecases/create_circle_invitation.dart';
import '../domain/usecases/create_elder_account.dart';
import '../domain/usecases/list_circle_members.dart';
import '../domain/usecases/list_my_care_recipients.dart';
import '../domain/usecases/list_pending_invitations.dart';
import '../domain/usecases/revoke_circle_invitation.dart';
import '../domain/usecases/update_care_recipient_city.dart';
import '../domain/usecases/update_care_recipient_interests.dart';
import 'add_care_recipient_sheet.dart';
import 'care_recipient_city_section.dart';
import 'care_recipient_interests_section.dart';
import 'circle_members_section.dart';
import 'sos_phone_section.dart';

/// Accueil du cercle : la liste de mes proches, les membres du cercle du proche
/// choisi et le bouton pour ajouter un proche.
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
  /// Null pendant le chargement.
  Result<List<CareRecipient>>? _list;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _openAddCareRecipient() async {
    final created = await showModalBottomSheet<CareRecipient>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      builder: (context) => AddCareRecipientSheet(
        createCareRecipient: widget.createCareRecipient,
        onCreationError: _load,
      ),
    );
    if (!mounted || created == null) return;
    _select(created.id);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('Le cercle de ${created.fullName} est créé.')),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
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
      ],
    );
    return Scaffold(
      primary: false,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _openAddCareRecipient,
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Ajouter un proche'),
      ),
      body: body,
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
          ? const [Text("Tu n’as pas encore de proche. Appuie sur « Ajouter un proche » pour créer son cercle.")]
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
