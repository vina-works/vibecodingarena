import 'package:flutter/material.dart';

import '../domain/entities/proposals.dart';
import '../domain/repositories/audio_recorder.dart';
import '../domain/usecases/add_proposals.dart';
import '../domain/usecases/dictate_and_extract.dart';
import 'dictation_controller.dart';
import 'proposals_form.dart';

/// Écran « Ajout par dictée » : l'aidant dicte un message, l'écran montre le
/// texte transcrit et les propositions. L'aidant les corrige, en retire, puis
/// les enregistre dans le planning.
class DictationPage extends StatefulWidget {
  const DictationPage({
    super.key,
    required this.careRecipientId,
    required this.recorder,
    required this.dictateAndExtract,
    required this.addProposals,
  });

  final String careRecipientId;
  final AudioRecorder recorder;
  final DictateAndExtract dictateAndExtract;
  final AddProposals addProposals;

  @override
  State<DictationPage> createState() => _DictationPageState();
}

class _DictationPageState extends State<DictationPage> {
  late final _controller = DictationController(
    careRecipientId: widget.careRecipientId,
    recorder: widget.recorder,
    dictateAndExtract: widget.dictateAndExtract,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajout par dictée')),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => _body(),
      ),
    );
  }

  Widget _body() {
    final c = _controller;
    return switch (c.step) {
      DictationStep.ready => _centered(
        const Text('Dicte tes rendez-vous, courses et dépenses en un message.'),
        _button('Dicter', Icons.mic, c.start),
      ),
      DictationStep.recording => _centered(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Annonce unique au lecteur d'écran lors du passage à l'enregistrement
            // pour ne pas couvrir la voix de l'aidant à chaque partiel reçu.
            Semantics(
              liveRegion: true,
              child: const Text('Enregistrement en cours'),
            ),
            const SizedBox(height: 8),
            Text(c.liveTranscript.isEmpty ? "Je t'écoute…" : c.liveTranscript),
          ],
        ),
        _button('Arrêter', Icons.stop, c.stop),
      ),
      DictationStep.processing => _centered(
        const Text('Je cherche les tâches et les dépenses de ton message.'),
        _button('Dicter', Icons.mic, null),
      ),
      DictationStep.failed => _centered(
        Text(c.error!.message),
        _button('Réessayer', Icons.refresh, c.retry),
      ),
      DictationStep.done => _result(c.dictation!),
    };
  }

  Widget _button(String label, IconData icon, VoidCallback? onPressed) =>
      FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      );

  Widget _centered(Widget message, Widget action) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DefaultTextStyle.merge(textAlign: TextAlign.center, child: message),
          const SizedBox(height: 16),
          action,
        ],
      ),
    ),
  );

  Widget _result(Dictation dictation) {
    final proposals = dictation.proposals;
    final title = Theme.of(context).textTheme.titleMedium;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Ton message', style: title),
        Text(dictation.text),
        const SizedBox(height: 16),
        if (proposals.tasks.isEmpty && proposals.expenses.isEmpty)
          const Text("Je n'ai trouvé ni tâche ni dépense dans ton message."),
        if (proposals.tasks.isNotEmpty || proposals.expenses.isNotEmpty)
          ProposalsForm(
            key: ObjectKey(dictation),
            careRecipientId: widget.careRecipientId,
            proposals: proposals,
            addProposals: widget.addProposals,
          ),
        const SizedBox(height: 16),
        Center(
          child: _button(
            'Dicter un autre message',
            Icons.mic,
            _controller.retry,
          ),
        ),
      ],
    );
  }
}
