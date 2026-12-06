import 'package:flutter/material.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/phone_sharing.dart';
import '../domain/usecases/get_my_phone_sharing.dart';
import '../domain/usecases/set_phone_shared_with_elder.dart';

/// Ce dont la section « Bouton SOS » a besoin : le numéro du compte (feature
/// auth) et son choix de partage dans le cercle.
class SosPhoneAccess {
  const SosPhoneAccess({
    required this.getMyPhone,
    required this.updateMyPhone,
    required this.getMyPhoneSharing,
    required this.setPhoneSharedWithElder,
  });

  final GetMyPhone getMyPhone;
  final UpdateMyPhone updateMyPhone;
  final GetMyPhoneSharing getMyPhoneSharing;
  final SetPhoneSharedWithElder setPhoneSharedWithElder;
}

/// Le réglage du bouton SOS de l'app Aîné, pour l'aidant principal seulement :
/// lui seul est appelé. Son numéro, et son choix de le partager dans ce cercle,
/// décoché par défaut. Le parent lui donne une `key` par personne aidée.
class SosPhoneSection extends StatefulWidget {
  const SosPhoneSection({
    super.key,
    required this.careRecipientId,
    required this.careRecipientName,
    required this.access,
  });

  final String careRecipientId;
  final String careRecipientName;
  final SosPhoneAccess access;

  @override
  State<SosPhoneSection> createState() => _SosPhoneSectionState();
}

class _SosPhoneSectionState extends State<SosPhoneSection> {
  final _phone = TextEditingController();

  /// Null pendant le chargement.
  Result<PhoneSharing>? _sharing;
  String? _loadError;
  bool _shared = false;

  /// Le numéro tel qu'il est enregistré, pour savoir s'il en manque un.
  String? _savedPhone;

  bool _savingPhone = false;
  bool _savingShare = false;
  String? _phoneInfo;
  String? _phoneError;
  String? _shareInfo;
  String? _shareError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final phone = await widget.access.getMyPhone();
    final sharing = await widget.access.getMyPhoneSharing(careRecipientId: widget.careRecipientId);
    if (!mounted) return;
    setState(() {
      _loadError = phone.when(ok: (_) => null, err: (e) => e.message) ??
          sharing.when(ok: (_) => null, err: (e) => e.message);
      _sharing = sharing;
      _savedPhone = phone.when(ok: (v) => v, err: (_) => null);
      _phone.text = _savedPhone ?? '';
      _shared = sharing.when(ok: (s) => s.shared, err: (_) => false);
    });
  }

  void _retry() {
    setState(() {
      _sharing = null;
      _loadError = null;
    });
    _load();
  }

  Future<void> _savePhone() async {
    setState(() {
      _savingPhone = true;
      _phoneInfo = null;
      _phoneError = null;
    });
    final res = await widget.access.updateMyPhone(_phone.text);
    final reloaded = res.isOk ? await widget.access.getMyPhone() : null;
    if (!mounted) return;
    setState(() {
      _savingPhone = false;
      res.when(
        ok: (_) {
          _phoneInfo = _phone.text.trim().isEmpty ? 'Ton numéro est effacé.' : 'Ton numéro est enregistré.';
          _savedPhone = reloaded?.when(ok: (v) => v, err: (_) => _savedPhone);
          if (_savedPhone != null) _phone.text = _savedPhone!;
        },
        err: (e) => _phoneError = e.message,
      );
    });
  }

  Future<void> _setShared(bool shared) async {
    setState(() {
      _savingShare = true;
      _shared = shared;
      _shareInfo = null;
      _shareError = null;
    });
    final res = await widget.access.setPhoneSharedWithElder(careRecipientId: widget.careRecipientId, shared: shared);
    if (!mounted) return;
    final name = widget.careRecipientName;
    setState(() {
      _savingShare = false;
      res.when(
        ok: (_) => _shareInfo = !shared
            ? '$name ne pourra plus t\'appeler avec le bouton SOS.'
            : _savedPhone == null
                ? 'C\'est noté. Enregistre aussi ton numéro pour que $name puisse t\'appeler.'
                : '$name pourra t\'appeler avec le bouton SOS.',
        err: (e) {
          _shared = !shared;
          _shareError = e.message;
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final sharing = _sharing;
    if (sharing == null) {
      return const Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement du bouton SOS'));
    }
    if (_loadError case final error?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(error)),
          TextButton(onPressed: _retry, child: const Text('Réessayer')),
        ],
      );
    }
    final isPrincipal = sharing.when(ok: (s) => s.isPrincipal, err: (_) => false);
    if (!isPrincipal) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final name = widget.careRecipientName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bouton SOS de $name', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '$name peut t\'appeler d\'un seul geste depuis son app. Indique ton numéro, puis choisis de le '
          'partager. Ton numéro vaut pour tous tes cercles ; ce choix, pour celui-ci seulement.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          enabled: !_savingPhone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _savingPhone ? null : _savePhone(),
          decoration: const InputDecoration(labelText: 'Mon téléphone'),
        ),
        _message(_phoneInfo, _phoneError, theme),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _savingPhone ? null : _savePhone,
            child: const Text('Enregistrer mon numéro'),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('$name peut m\'appeler avec le bouton SOS'),
          value: _shared,
          onChanged: _savingShare ? null : _setShared,
        ),
        if (_shared && _savedPhone == null)
          Semantics(
            liveRegion: true,
            child: const Text('Enregistre ton numéro pour que le bouton SOS puisse t\'appeler.'),
          ),
        _message(_shareInfo, _shareError, theme),
      ],
    );
  }

  Widget _message(String? info, String? error, ThemeData theme) {
    final text = error ?? info;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        liveRegion: true,
        child: Text(text, style: error == null ? null : TextStyle(color: theme.colorScheme.error)),
      ),
    );
  }
}
