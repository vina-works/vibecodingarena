import 'package:flutter/material.dart';

import '../domain/usecases/propose_visit.dart';
import 'date_format.dart';

/// Boîte de dialogue pour proposer une visite à la personne aidée : un jour,
/// une heure de début et de fin, un message et un lieu facultatifs. Se ferme
/// sur `true` quand la proposition est partie.
class ProposeVisitDialog extends StatefulWidget {
  const ProposeVisitDialog({
    super.key,
    required this.careRecipientId,
    required this.proposeVisit,
    required this.now,
  });

  final String careRecipientId;
  final ProposeVisit proposeVisit;

  /// Sert à proposer « demain » par défaut. Injectable pour que les tests figent l'heure.
  final DateTime Function() now;

  @override
  State<ProposeVisitDialog> createState() => _ProposeVisitDialogState();
}

class _ProposeVisitDialogState extends State<ProposeVisitDialog> {
  final _messageCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  late DateTime _day;
  TimeOfDay _start = const TimeOfDay(hour: 15, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 16, minute: 0);
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Un jour civil, pas 24 heures : le jour du changement d'heure, « demain »
    // ne doit pas retomber sur aujourd'hui.
    final today = widget.now();
    _day = DateTime(today.year, today.month, today.day + 1);
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  DateTime _at(TimeOfDay time) =>
      DateTime(_day.year, _day.month, _day.day, time.hour, time.minute);

  Future<void> _pickDay() async {
    final today = widget.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );
    if (picked == null) return;
    setState(() {
      if (!start) {
        _end = picked;
        return;
      }
      // Changer le début garde la durée : sinon la fin, restée en arrière,
      // ferait échouer le premier envoi.
      final minutes =
          _end.hour * 60 + _end.minute - (_start.hour * 60 + _start.minute);
      final endMinutes =
          (picked.hour * 60 + picked.minute + (minutes > 0 ? minutes : 60))
              .clamp(0, 23 * 60 + 59);
      _start = picked;
      _end = TimeOfDay(hour: endMinutes ~/ 60, minute: endMinutes % 60);
    });
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.proposeVisit(
      careRecipientId: widget.careRecipientId,
      startsAt: _at(_start),
      endsAt: _at(_end),
      message: _messageCtrl.text,
      location: _locationCtrl.text,
    );
    if (!mounted) return;
    result.when(
      ok: (_) => Navigator.of(context).pop(true),
      err: (error) => setState(() {
        _busy = false;
        _error = error.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Pendant l'envoi, le retour ne ferme pas la boîte : la visite part quand
    // même, et sans la boîte l'aidant ne verrait ni confirmation ni erreur.
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Proposer une visite à ton proche'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  "La visite est proposée à ton proche : elle n'est jamais imposée sans son accord.",
                ),
                const SizedBox(height: 16),
                Semantics(
                  label:
                      'Jour de la visite, le ${formatDate(_day)}. Appuie pour changer',
                  excludeSemantics: true,
                  button: true,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _pickDay,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('Le ${formatDate(_day)}'),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Semantics(
                      label:
                          'Début de la visite, à ${formatTime(_at(_start))}. Appuie pour changer',
                      excludeSemantics: true,
                      button: true,
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _pickTime(start: true),
                        child: Text('De ${formatTime(_at(_start))}'),
                      ),
                    ),
                    Semantics(
                      label:
                          'Fin de la visite, à ${formatTime(_at(_end))}. Appuie pour changer',
                      excludeSemantics: true,
                      button: true,
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _pickTime(start: false),
                        child: Text('à ${formatTime(_at(_end))}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _messageCtrl,
                  enabled: !_busy,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Message (facultatif)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _locationCtrl,
                  enabled: !_busy,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Lieu (facultatif)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Envoi...' : 'Envoyer la proposition'),
          ),
        ],
      ),
    );
  }
}
