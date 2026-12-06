import 'package:flutter/material.dart';

import 'text_dictation_controller.dart';

/// Barre compacte pour dicter du texte en streaming dans un champ existant.
class TextDictationBar extends StatefulWidget {
  const TextDictationBar({
    super.key,
    required this.controller,
    required this.targetController,
    this.enabled = true,
    this.startLabel = 'Dicter',
    this.stopLabel = 'Arrêter la dictée',
  });

  final TextDictationController controller;
  final TextEditingController targetController;
  final bool enabled;
  final String startLabel;
  final String stopLabel;

  @override
  State<TextDictationBar> createState() => _TextDictationBarState();
}

class _TextDictationBarState extends State<TextDictationBar> {
  String _prefix = '';

  @override
  void dispose() {
    if (widget.controller.isActive) {
      widget.controller.cancel();
    }
    super.dispose();
  }

  Future<void> _start() async {
    _prefix = widget.targetController.text.trimRight();
    await widget.controller.start();
  }

  Future<void> _stop() async {
    final finalText = await widget.controller.stop();
    if (finalText == null || !mounted) return;
    final combined = _prefix.isEmpty ? finalText : '$_prefix $finalText';
    widget.targetController.value = TextEditingValue(
      text: combined,
      selection: TextSelection.collapsed(offset: combined.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (ctrl.isRecording) ...[
                  FilledButton.tonalIcon(
                    onPressed: widget.enabled ? _stop : null,
                    icon: const Icon(Icons.stop),
                    label: Text(widget.stopLabel),
                  ),
                  TextButton(
                    onPressed: widget.enabled ? ctrl.cancel : null,
                    child: const Text('Annuler'),
                  ),
                ] else if (ctrl.isBusy)
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.mic),
                    label: Text(
                      ctrl.status == TextDictationStatus.starting
                          ? 'Démarrage...'
                          : 'Traitement...',
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: widget.enabled ? _start : null,
                    icon: const Icon(Icons.mic),
                    label: Text(widget.startLabel),
                  ),
              ],
            ),
            if (ctrl.isRecording)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ctrl.liveTranscript.isEmpty
                        ? 'Écoute en cours...'
                        : ctrl.liveTranscript,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
            if (ctrl.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    ctrl.error!.message,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
