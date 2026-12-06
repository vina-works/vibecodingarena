import 'package:flutter/material.dart';

import '../composition.dart';
import '../domain/entities/circle_message.dart';
import '../domain/usecases/send_message.dart' show maxMessageLength;
import 'chat_controller.dart';

/// Le fil du cercle : les messages, du plus ancien au plus récent, et un champ pour écrire.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.careRecipientId,
    required this.currentUserId,
    required this.useCases,
  });

  final String careRecipientId;

  /// Sert à reconnaître mes messages et à les ranger à droite.
  final String? currentUserId;
  final ChatUseCases useCases;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late final ChatController _controller;
  final _field = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller = ChatController(widget.useCases, careRecipientId: widget.careRecipientId)
      ..addListener(_scrollToEnd)
      ..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    if (_controller.sending) return;
    final sent = await _controller.send(_field.text);
    if (sent) _field.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Le fil du cercle')),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => Column(
          children: [
            Expanded(child: _messages(context)),
            if (_controller.error != null && _controller.messages.isNotEmpty)
              _Error(message: _controller.error!),
            _composer(context),
          ],
        ),
      ),
    );
  }

  Widget _messages(BuildContext context) {
    if (_controller.loading && _controller.messages.isEmpty) {
      return const Center(child: CircularProgressIndicator(semanticsLabel: 'Chargement du fil'));
    }
    if (_controller.error != null && _controller.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_controller.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _controller.load, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
    }
    if (_controller.messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aucun message pour le moment. Écris le premier.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemCount: _controller.messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final message = _controller.messages[i];
        return _Bubble(message: message, mine: message.authorId == widget.currentUserId);
      },
    );
  }

  Widget _composer(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _field,
                minLines: 1,
                maxLines: 5,
                maxLength: maxMessageLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Ton message',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Envoyer',
              onPressed: _controller.sending ? null : _send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final CircleMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final time = TimeOfDay.fromDateTime(message.createdAt.toLocal());
    final hour =
        '${time.hour} h ${time.minute.toString().padLeft(2, '0')}';
    final author = mine ? 'Moi' : (message.authorName.isEmpty ? 'Un membre' : message.authorName);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: mine ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$author, $hour',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: mine ? scheme.onPrimary : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  message.body,
                  style: TextStyle(color: mine ? scheme.onPrimary : scheme.onSurface),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
