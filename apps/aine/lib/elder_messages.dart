import 'package:flutter/material.dart';
import 'package:vca_messages/vca_messages.dart';

import 'elder_error_message.dart';
import 'home_tabs.dart';
import 'speech.dart';

/// L'onglet Messages, comme la maquette robert-messages : le dernier message d'un proche mis en
/// avant, à écouter, et de quoi répondre. Robert peut toujours écrire, même sans message reçu
/// (décision d'Antoine). Les messages du package tutoient : on les traduit ici à « vous ».
class ElderMessagesTab extends StatefulWidget {
  const ElderMessagesTab({
    super.key,
    required this.careRecipientId,
    required this.messages,
    required this.speech,
    this.reads = 0,
  });

  final String careRecipientId;
  final MessagesFeature messages;
  final SpeechSynthesizer speech;

  /// Monte à chaque ouverture de l'onglet : le fil se relit sans fermer une réponse en cours.
  final int reads;

  @override
  State<ElderMessagesTab> createState() => _ElderMessagesTabState();
}

class _ElderMessagesTabState extends State<ElderMessagesTab> {
  final _draft = TextEditingController();
  bool _loading = true;
  List<CircleMessage> _messages = const [];
  String? _loadError;
  bool _writing = false;
  bool _sending = false;

  /// La dernière phrase d'état (envoi, lecture à voix haute) et si c'est une erreur.
  (String, bool)? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ElderMessagesTab old) {
    super.didUpdateWidget(old);
    if (old.reads != widget.reads) _load();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    final res = await widget.messages.listMessages(careRecipientId: widget.careRecipientId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      res.when(
        ok: (messages) => _messages = messages,
        err: (e) => _loadError = elderErrorMessage(
          e,
          fallback: "Vos messages n'ont pas pu se charger. Réessayez.",
        ),
      );
    });
  }

  Future<void> _send() async {
    final text = _draft.text.trim();
    // Vérifié ici aussi : le use case répond au tutoiement.
    final local = text.isEmpty
        ? "Écrivez votre message avant de l'envoyer."
        : text.length > circleMessageMaxLength
        ? 'Votre message est trop long. Raccourcissez-le.'
        : null;
    setState(() {
      _status = local == null ? null : (local, true);
      _sending = local == null;
    });
    if (local != null) return;
    final res = await widget.messages.sendMessage(
      careRecipientId: widget.careRecipientId,
      body: text,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      res.when(
        ok: (_) {
          _draft.clear();
          _writing = false;
          _status = ('Votre message est parti.', false);
        },
        err: (e) => _status = (
          elderErrorMessage(e, fallback: "Votre message n'est pas parti. Réessayez."),
          true,
        ),
      );
    });
    if (res.isOk) await _load();
  }

  Future<void> _listen(CircleMessage message) async {
    setState(() => _status = null);
    final res = await widget.speech.speak('${message.authorName} vous a écrit : ${message.body}');
    if (!mounted || res.isOk) return;
    setState(() => _status = ("Je n'ai pas pu lire le message. Réessayez.", true));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final featured = _messages.where((m) => !m.isMine).lastOrNull;
    final status = _status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Mes messages',
          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (featured != null)
          Semantics(
            header: true,
            child: Text(
              '${featured.authorName} vous a écrit',
              style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        const SizedBox(height: 16),
        if (_loadError case final error?) ...[
          _notice(theme, error, true),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 32),
            label: const Text('Réessayer'),
          ),
        ] else ...[
          if (featured == null)
            Text(noCircleMessagesMessage, style: theme.textTheme.bodyLarge)
          else
            _card(theme, featured),
          const SizedBox(height: 24),
          if (_writing) ...[
            TextField(
              controller: _draft,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              style: theme.textTheme.bodyLarge,
              decoration: const InputDecoration(labelText: 'Votre message'),
            ),
            const SizedBox(height: 16),
          ],
          if (status != null) ...[_notice(theme, status.$1, status.$2), const SizedBox(height: 16)],
          if (_writing) ...[
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send, size: 32),
              label: const Text('Envoyer'),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _sending ? null : () => setState(() => _writing = false),
              child: const Text('Annuler'),
            ),
          ] else
            FilledButton.icon(
              onPressed: () => setState(() {
                _writing = true;
                _status = null;
              }),
              icon: const Icon(Icons.edit, size: 32),
              label: Text(featured == null ? 'Donner des nouvelles' : 'Répondre'),
            ),
        ],
      ],
    );
  }

  Widget _card(ThemeData theme, CircleMessage message) {
    final name = message.authorName;
    final nameStyle = theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Text(
                    name.characters.first.toUpperCase(),
                    style: nameStyle?.copyWith(color: theme.colorScheme.onSecondaryContainer),
                  ),
                ),
                const SizedBox(width: 16),
                // Le prénom souligné, comme `.s-prenom` des maquettes.
                Expanded(
                  child: Text(
                    name,
                    style: nameStyle?.copyWith(
                      decoration: TextDecoration.underline,
                      decorationThickness: 3,
                      decorationColor: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('« ${message.body} »', style: const TextStyle(fontSize: 28, height: 38 / 28)),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _listen(message),
              icon: const Icon(Icons.play_arrow, size: 32),
              label: const Text('Écouter'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notice(ThemeData theme, String text, bool isError) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: theme.textTheme.titleMedium?.copyWith(color: isError ? theme.colorScheme.error : null),
    ),
  );
}
