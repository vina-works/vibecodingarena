import 'package:flutter/material.dart';
import 'package:vca_ocr/vca_ocr.dart';

/// `OcrController` n'expose qu'un message, pas un code : l'échec peut venir du
/// réseau comme d'une photo illisible. Une seule phrase couvre les deux causes,
/// plutôt que de deviner d'après le texte renvoyé par le serveur.
const unreadableDocumentMessage =
    "Je n'ai pas réussi à lire ce document. Vérifie ta connexion, puis réessaie "
    'avec une photo plus nette.';

/// Écran « Lire un document » pour la personne aidée : photo d'un document,
/// texte extrait affiché en grand, relire ou fermer.
class DocumentReadPage extends StatefulWidget {
  const DocumentReadPage({
    super.key,
    required this.controller,
    required this.pickImage,
  });

  final OcrController controller;
  final Future<OcrImageInput?> Function() pickImage;

  @override
  State<DocumentReadPage> createState() => _DocumentReadPageState();
}

class _DocumentReadPageState extends State<DocumentReadPage> {
  bool _picking = false;
  String? _extractedText;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.clear();
    });
  }

  Future<void> _pickAndExtract() async {
    if (_picking || widget.controller.busy) return;
    setState(() => _picking = true);

    OcrImageInput? picked;
    try {
      picked = await widget.pickImage();
    } finally {
      if (mounted) setState(() => _picking = false);
    }

    if (picked == null || !mounted) return;

    setState(() {
      _errorMessage = null;
    });

    final result = await widget.controller.extractFromImage(picked);
    if (!mounted) return;

    setState(() {
      if (result == null) {
        _extractedText = null;
        _errorMessage = unreadableDocumentMessage;
      } else {
        final text = result.text.trim();
        if (text.isEmpty) {
          _extractedText = null;
          _errorMessage = unreadableDocumentMessage;
        } else {
          _extractedText = text;
          _errorMessage = null;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final isBusy = widget.controller.busy || _picking;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Lire un document',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Expanded(child: _buildBody(theme, isBusy)),
                      const SizedBox(height: 16),
                      ..._buildActions(theme, isBusy),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, bool isBusy) {
    if (isBusy) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 56,
              height: 56,
              child: CircularProgressIndicator(strokeWidth: 4),
            ),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Text(
                'Lecture du document en cours...',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage case final error?) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline,
                size: 64,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_extractedText case final text?) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.colorScheme.outlineVariant, width: 2),
        ),
        child: SingleChildScrollView(
          child: Text(
            text,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: 26,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.document_scanner,
              size: 80,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              "Prends une photo d'un courrier ou d'une affiche pour lire son texte en grand.",
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildActions(ThemeData theme, bool isBusy) {
    if (_extractedText != null) {
      return [
        FilledButton.icon(
          onPressed: isBusy ? null : _pickAndExtract,
          icon: const Icon(Icons.camera_alt, size: 32),
          label: const Text('Relire'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(80)),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: isBusy ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 32),
          label: const Text('Fermer'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
          ),
        ),
      ];
    }

    if (_errorMessage != null) {
      return [
        FilledButton.icon(
          onPressed: isBusy ? null : _pickAndExtract,
          icon: const Icon(Icons.refresh, size: 32),
          label: const Text('Réessayer'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(80)),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: isBusy ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 32),
          label: const Text('Fermer'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
          ),
        ),
      ];
    }

    return [
      FilledButton.icon(
        onPressed: isBusy ? null : _pickAndExtract,
        icon: const Icon(Icons.camera_alt, size: 32),
        label: const Text('Prendre une photo'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(80)),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: isBusy ? null : () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close, size: 32),
        label: const Text('Fermer'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(64)),
      ),
    ];
  }
}
