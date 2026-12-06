import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/circle_message.dart';
import '../domain/usecases/list_circle_messages.dart';
import '../domain/usecases/send_circle_message.dart';

/// Le fil du cercle d'une personne aidée, d'après la maquette `aidant-cercle.html` :
/// des bulles compactes signées par leur auteur, groupées par jour, et une saisie en pilule.
class CircleMessagesPage extends StatefulWidget {
  const CircleMessagesPage({
    super.key,
    required this.careRecipientId,
    required this.listMessages,
    required this.sendMessage,
    this.now = DateTime.now,
  });

  final String careRecipientId;
  final ListCircleMessages listMessages;
  final SendCircleMessage sendMessage;

  /// L'heure courante, injectable pour les tests (« Aujourd'hui », « Hier »).
  final DateTime Function() now;

  @override
  State<CircleMessagesPage> createState() => _CircleMessagesPageState();
}

class _CircleMessagesPageState extends State<CircleMessagesPage> {
  final _text = TextEditingController();
  Result<List<CircleMessage>>? _messages;
  AppError? _sendError;
  bool _sending = false;
  int _circleVersion = 0;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _load();
  }

  @override
  void didUpdateWidget(CircleMessagesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Le cadre garde cet écran quand on change de proche : le fil affiché doit suivre.
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _circleVersion++;
      _messages = null;
      _sendError = null;
      _sending = false;
      // Un brouillon écrit pour un proche ne part pas au cercle d'un autre.
      _text.clear();
      _load();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    final result = await widget.listMessages(careRecipientId: widget.careRecipientId);
    if (mounted && version == _loadVersion) setState(() => _messages = result);
  }

  Future<void> _send() async {
    if (_sending) return;
    final circleVersion = _circleVersion;
    final draft = _text.text;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    final result = await widget.sendMessage(
      careRecipientId: widget.careRecipientId,
      body: draft,
    );
    // Un résultat d'envoi ne modifie que le cercle depuis lequel il est parti.
    if (!mounted || circleVersion != _circleVersion) return;
    setState(() {
      _sending = false;
      _sendError = result.when(ok: (_) => null, err: (e) => e);
    });
    if (result.isOk) {
      if (_text.text == draft) _text.clear();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canSend = !_sending && _text.text.trim().isNotEmpty;
    return Column(
      children: [
        Expanded(
          child: switch (_messages) {
            null => const Center(
              child: CircularProgressIndicator(semanticsLabel: 'Chargement des messages'),
            ),
            Err(:final error) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error.message, style: TextStyle(color: scheme.error)),
                  TextButton(onPressed: _load, child: const Text('Réessayer')),
                ],
              ),
            ),
            Ok(:final value) when value.isEmpty => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aucun message pour l\'instant. Écris le premier au cercle.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            Ok(:final value) => _Thread(messages: value, now: widget.now()),
          },
        ),
        if (_sendError != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_sendError!.message, style: TextStyle(color: scheme.error)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Écrire au cercle',
                    filled: true,
                    fillColor: scheme.surface,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(color: scheme.onSurface, width: 3),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide(color: scheme.onSurface, width: 3),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: canSend ? _send : null, child: const Text('Envoyer')),
            ],
          ),
        ),
      ],
    );
  }
}

/// Les messages, groupés par jour, le plus récent en bas.
class _Thread extends StatelessWidget {
  const _Thread({required this.messages, required this.now});

  final List<CircleMessage> messages;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    DateTime? day;
    for (final message in messages) {
      final at = message.createdAt.toLocal();
      final thisDay = DateTime(at.year, at.month, at.day);
      if (thisDay != day) {
        day = thisDay;
        children.add(_DayChip(label: _dayLabel(thisDay, now)));
      }
      children.add(_Bubble(message: message));
    }
    // reverse : le fil s'ouvre en bas, sur le dernier message.
    return ListView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      children: children.reversed.toList(),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 12, bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final CircleMessage message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final mine = message.isMine;
    final ink = mine ? scheme.onPrimary : scheme.onSurface;
    const r = Radius.circular(16);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.84),
        child: Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          decoration: BoxDecoration(
            color: mine ? scheme.primary : scheme.surface,
            border: Border.all(color: mine ? scheme.primary : scheme.outline, width: 2),
            borderRadius: BorderRadius.only(
              topLeft: r,
              topRight: r,
              bottomLeft: mine ? r : const Radius.circular(4),
              bottomRight: mine ? const Radius.circular(4) : r,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      mine ? 'Moi' : message.authorName,
                      style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _hour(message.createdAt.toLocal()),
                    style: text.labelMedium?.copyWith(color: ink.withValues(alpha: 0.8)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(message.body, style: text.bodyLarge?.copyWith(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}

const _days = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String _hour(DateTime at) => '${at.hour} h ${at.minute.toString().padLeft(2, '0')}';

String _dayLabel(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return "Aujourd'hui";
  if (day == DateTime(today.year, today.month, today.day - 1)) return 'Hier';
  final date =
      '${_days[day.weekday - 1]} ${day.day == 1 ? '1er' : day.day} ${_months[day.month - 1]}';
  return day.year == today.year ? date : '$date ${day.year}';
}
