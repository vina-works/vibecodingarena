import 'package:flutter/material.dart';

import '../domain/entities/proposals.dart';
import '../domain/repositories/audio_recorder.dart';
import '../domain/usecases/dictate_and_extract.dart';
import 'dictation_controller.dart';

/// Écran « Ajout par dictée » : l'aidant dicte un message, l'écran montre le
/// texte transcrit et les propositions. Leur vérification et leur ajout viennent
/// avec FAM-10.
class DictationPage extends StatefulWidget {
  const DictationPage({
    super.key,
    required this.careRecipientId,
    required this.recorder,
    required this.dictateAndExtract,
  });

  final String careRecipientId;
  final AudioRecorder recorder;
  final DictateAndExtract dictateAndExtract;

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
      body: ListenableBuilder(listenable: _controller, builder: (context, _) => _body()),
    );
  }

  Widget _body() {
    final c = _controller;
    return switch (c.step) {
      DictationStep.ready => _centered(
          const Text('Dicte tes rendez-vous, courses et dépenses en un message.'),
          _button('Dicter', Icons.mic, c.start)),
      DictationStep.recording => _centered(
          const Text('Enregistrement en cours'), _button('Arrêter', Icons.stop, c.stop)),
      DictationStep.processing => _centered(
          const Text('Je cherche les tâches et les dépenses de ton message.'),
          _button('Dicter', Icons.mic, null)),
      DictationStep.failed => _centered(
          Text(c.error!.message), _button('Réessayer', Icons.refresh, c.retry)),
      DictationStep.done => _result(c.dictation!),
    };
  }

  Widget _button(String label, IconData icon, VoidCallback? onPressed) =>
      FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));

  Widget _centered(Widget message, Widget action) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DefaultTextStyle.merge(textAlign: TextAlign.center, child: message),
            const SizedBox(height: 16),
            action,
          ]),
        ),
      );

  Widget _result(Dictation dictation) {
    final proposals = dictation.proposals;
    final title = Theme.of(context).textTheme.titleMedium;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Ton message', style: title),
      Text(dictation.text),
      const SizedBox(height: 16),
      if (proposals.tasks.isEmpty && proposals.expenses.isEmpty)
        const Text("Je n'ai trouvé ni tâche ni dépense dans ton message."),
      if (proposals.tasks.isNotEmpty) Text('Tâches proposées', style: title),
      for (final task in proposals.tasks)
        ListTile(title: Text(task.title), subtitle: Text(proposedTaskLabel(task))),
      if (proposals.expenses.isNotEmpty) Text('Dépenses proposées', style: title),
      for (final expense in proposals.expenses)
        ListTile(title: Text(expense.title), subtitle: Text(euroLabel(expense.amount))),
      const SizedBox(height: 16),
      Center(child: _button('Dicter un autre message', Icons.mic, _controller.retry)),
    ]);
  }
}

/// Type et échéance d'une tâche proposée, par exemple « Rendez-vous, le 9/12/2026 à 14h30 ».
String proposedTaskLabel(ProposedTask task) {
  final type = switch (task.type) {
    ProposedTaskType.rdv => 'Rendez-vous',
    ProposedTaskType.course => 'Course',
    ProposedTaskType.depense => 'Dépense',
    ProposedTaskType.accompagnement => 'Accompagnement',
  };
  final due = task.dueAt?.toLocal();
  if (due == null) return '$type, sans échéance';
  final minutes = due.minute.toString().padLeft(2, '0');
  return '$type, le ${due.day}/${due.month}/${due.year} à ${due.hour}h$minutes';
}

/// Montant en euros à la française, par exemple « 23,50 € ». L'espace est
/// insécable pour que le symbole ne passe pas seul à la ligne.
String euroLabel(double amount) => '${amount.toStringAsFixed(2).replaceAll('.', ',')} €';
