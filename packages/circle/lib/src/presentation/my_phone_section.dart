import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/usecases/set_phone_shared.dart';

typedef ReadMyPhone = Future<Result<String?>> Function();
typedef SaveMyPhone = Future<Result<String?>> Function(String phone);

class MyPhoneSection extends StatefulWidget {
  const MyPhoneSection({
    super.key,
    required this.readMyPhone,
    required this.saveMyPhone,
    required this.setPhoneShared,
    required this.careRecipientId,
    required this.phoneShared,
  });

  final ReadMyPhone readMyPhone;
  final SaveMyPhone saveMyPhone;
  final SetPhoneShared setPhoneShared;
  final String careRecipientId;
  final bool phoneShared;

  @override
  State<MyPhoneSection> createState() => _MyPhoneSectionState();
}

class _MyPhoneSectionState extends State<MyPhoneSection> {
  final _phoneController = TextEditingController();
  late bool _shared = widget.phoneShared;
  String? _savedPhone;
  bool _phoneTouched = false;
  bool _savingPhone = false;
  bool _savingShared = false;
  String? _phoneError;
  String? _readError;
  String? _sharedError;

  bool get _busy => _savingPhone || _savingShared;

  @override
  void initState() {
    super.initState();
    _loadPhone();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _loadPhone() async {
    final res = await widget.readMyPhone();
    if (!mounted) return;
    res.when(
      ok: (phone) {
        setState(() {
          if (!_phoneTouched) {
            _savedPhone = phone;
            if (_phoneController.text.isEmpty) {
              _phoneController.text = phone ?? '';
            }
          }
        });
      },
      err: (error) {
        setState(() => _readError = error.message);
      },
    );
  }

  Future<void> _savePhone() async {
    setState(() {
      _savingPhone = true;
      _phoneError = null;
      _readError = null;
    });
    final res = await widget.saveMyPhone(_phoneController.text);
    if (!mounted) return;
    setState(() => _savingPhone = false);
    res.when(
      ok: (normalized) {
        setState(() {
          _phoneTouched = true;
          _savedPhone = normalized;
          _phoneController.text = normalized ?? '';
        });
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              normalized == null ? 'Numéro effacé.' : 'Numéro enregistré.',
            ),
          ),
        );
      },
      err: (error) {
        setState(() => _phoneError = error.message);
      },
    );
  }

  Future<void> _toggleShared(bool? value) async {
    final target = value ?? false;
    final previous = _shared;
    setState(() {
      _shared = target;
      _savingShared = true;
      _sharedError = null;
    });
    final res = await widget.setPhoneShared(
      careRecipientId: widget.careRecipientId,
      shared: target,
    );
    if (!mounted) return;
    setState(() => _savingShared = false);
    res.when(
      ok: (member) {
        setState(() => _shared = member.phoneSharedWithElder);
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              member.phoneSharedWithElder
                  ? 'Partage enregistré.'
                  : 'Partage retiré.',
            ),
          ),
        );
      },
      err: (error) {
        setState(() {
          _shared = previous;
          _sharedError = error.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _phoneError ?? _readError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _phoneController,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _busy ? null : _savePhone(),
          decoration: const InputDecoration(
            labelText: 'Mon téléphone',
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _busy ? null : _savePhone,
            child: const Text('Enregistrer mon téléphone'),
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          title: const Text("Mon proche peut m'appeler avec le bouton SOS"),
          value: _shared,
          onChanged: _busy ? null : _toggleShared,
          contentPadding: EdgeInsets.zero,
        ),
        if (_shared && _savedPhone == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Renseigne ton numéro pour que le bouton SOS fonctionne.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (_sharedError case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ),
      ],
    );
  }
}
