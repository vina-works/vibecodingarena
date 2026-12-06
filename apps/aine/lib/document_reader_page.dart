import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_ocr/vca_ocr.dart';
import 'package:vca_shared/vca_shared.dart';

import 'document_picker.dart';
import 'speech.dart';

const _unreadableMessage =
    "Je n'ai pas pu lire ce document. Reprenez la photo en vous approchant, "
    'avec plus de lumière.';
const _unreachableMessage =
    "La lecture n'a pas abouti. Vérifiez votre connexion, puis réessayez.";
const _cameraMessage =
    "L'appareil photo n'a pas pu s'ouvrir. Réessayez, ou choisissez une photo "
    'déjà prise.';
const _speechMessage = "Je n'ai pas pu lire ce texte à voix haute. Réessayez.";

enum _Phase { choose, reading, result, failed }

/// Lecture simplifiée d'un document : une photo, puis son texte en très grand
/// et fort contraste, à écouter si la personne le souhaite. Rien n'est gardé :
/// ni la photo ni le texte ne quittent cet écran.
class DocumentReaderPage extends StatefulWidget {
  const DocumentReaderPage({
    super.key,
    required this.extractText,
    required this.pickImage,
    required this.speech,
  });

  final ExtractTextFromImage extractText;
  final PickDocumentImage pickImage;
  final SpeechSynthesizer speech;

  @override
  State<DocumentReaderPage> createState() => _DocumentReaderPageState();
}

class _DocumentReaderPageState extends State<DocumentReaderPage> {
  _Phase _phase = _Phase.choose;
  OcrImageInput? _lastInput;
  String _text = '';
  String? _message;
  bool _unreadable = false;

  bool _playing = false;
  bool _hasPlayed = false;
  String? _speechError;
  int _generation = 0;

  @override
  void dispose() {
    _generation++;
    unawaited(widget.speech.stop());
    super.dispose();
  }

  Future<void> _pick(DocumentImageSource source) async {
    final OcrImageInput? input;
    try {
      input = await widget.pickImage(source);
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = _cameraMessage);
      return;
    }
    if (input == null || !mounted) return;
    await _read(input);
  }

  Future<void> _read(OcrImageInput input) async {
    setState(() {
      _lastInput = input;
      _phase = _Phase.reading;
      _message = null;
    });
    final res = await widget.extractText(input);
    if (!mounted) return;
    setState(() {
      res.when(
        ok: (result) {
          _text = result.text;
          _phase = _Phase.result;
        },
        err: (error) {
          _unreadable = error.code == AppErrorCode.validation;
          _message = _unreadable ? _unreadableMessage : _unreachableMessage;
          _phase = _Phase.failed;
        },
      );
    });
  }

  Future<void> _listen() async {
    final generation = ++_generation;
    setState(() {
      _playing = true;
      _hasPlayed = false;
      _speechError = null;
    });
    final res = await widget.speech.speak(_text);
    if (!mounted || generation != _generation) return;
    setState(() {
      _playing = false;
      res.when(
        ok: (_) => _hasPlayed = true,
        err: (_) => _speechError = _speechMessage,
      );
    });
  }

  Future<void> _stopListening() async {
    // Toute réponse de la lecture interrompue devient obsolète.
    _generation++;
    setState(() {
      _playing = false;
      _hasPlayed = true;
    });
    await widget.speech.stop();
  }

  void _restart() {
    if (_playing) unawaited(_stopListening());
    setState(() {
      _phase = _Phase.choose;
      _lastInput = null;
      _text = '';
      _message = null;
      _hasPlayed = false;
      _speechError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (body, actions) = switch (_phase) {
      _Phase.choose => (_choose(theme), _chooseActions()),
      _Phase.reading => (_reading(theme), const <Widget>[]),
      _Phase.result => (_result(theme), _resultActions(theme)),
      _Phase.failed => (_failed(theme), _failedActions()),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Lire un document')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: SingleChildScrollView(child: body)),
                  if (actions.isNotEmpty) const SizedBox(height: 16),
                  ...actions,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _error(ThemeData theme, String message) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: theme.textTheme.titleLarge?.copyWith(
        color: theme.colorScheme.error,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _choose(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Prenez en photo un courrier, une ordonnance ou une affiche. '
        "Le texte s'affichera en grand.",
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      if (_message case final message?) ...[
        const SizedBox(height: 24),
        _error(theme, message),
      ],
    ],
  );

  List<Widget> _chooseActions() => [
    FilledButton.icon(
      onPressed: () => _pick(DocumentImageSource.camera),
      icon: const Icon(Icons.photo_camera, size: 40),
      label: const Text('Prendre une photo'),
    ),
    const SizedBox(height: 16),
    OutlinedButton.icon(
      onPressed: () => _pick(DocumentImageSource.gallery),
      icon: const Icon(Icons.photo_library, size: 32),
      label: const Text('Choisir une photo'),
    ),
  ];

  Widget _reading(ThemeData theme) => Column(
    children: [
      Semantics(label: 'Chargement', child: const CircularProgressIndicator()),
      const SizedBox(height: 24),
      Semantics(
        liveRegion: true,
        child: Text(
          'Lecture du document en cours...',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
      ),
    ],
  );

  Widget _result(ThemeData theme) => Text(
    _text,
    style: theme.textTheme.headlineLarge?.copyWith(
      fontSize: 36,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurface,
    ),
  );

  List<Widget> _resultActions(ThemeData theme) {
    final label = _playing
        ? 'Arrêter'
        : _hasPlayed
        ? 'Réécouter'
        : 'Écouter';
    final icon = _playing
        ? Icons.stop
        : _hasPlayed
        ? Icons.replay
        : Icons.volume_up;
    return [
      if (_speechError case final message?) ...[
        _error(theme, message),
        const SizedBox(height: 16),
      ],
      FilledButton.icon(
        onPressed: _playing ? _stopListening : _listen,
        icon: Icon(icon, size: 40),
        label: Text(label),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: _restart,
        icon: const Icon(Icons.document_scanner, size: 32),
        label: const Text('Lire un autre document'),
      ),
    ];
  }

  Widget _failed(ThemeData theme) => _error(theme, _message ?? '');

  List<Widget> _failedActions() => [
    // Une photo illisible donnerait la même erreur : il faut en refaire une.
    // Un service injoignable, lui, se relit avec la même photo.
    if (_unreadable)
      FilledButton.icon(
        onPressed: () => _pick(DocumentImageSource.camera),
        icon: const Icon(Icons.photo_camera, size: 32),
        label: const Text('Reprendre la photo'),
      )
    else
      FilledButton.icon(
        onPressed: () => _read(_lastInput!),
        icon: const Icon(Icons.refresh, size: 32),
        label: const Text('Réessayer'),
      ),
    const SizedBox(height: 16),
    OutlinedButton.icon(
      onPressed: _restart,
      icon: const Icon(Icons.photo_library, size: 32),
      label: const Text('Choisir une autre photo'),
    ),
  ];
}
