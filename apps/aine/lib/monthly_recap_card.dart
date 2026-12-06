import 'package:flutter/material.dart';
import 'package:vca_recap/vca_recap.dart';

/// Message d'erreur affiché lorsque le Carnet du mois n'a pas pu se charger.
const monthlyRecapLoadErrorMessage =
    "Votre Carnet du mois n'a pas pu être chargé. Réessayez.";

/// Carte montrant uniquement le dernier Carnet du mois de la personne aidée,
/// rédigée en « vous ». Elle n'offre aucune génération ni administration.
class MonthlyRecapCard extends StatefulWidget {
  const MonthlyRecapCard({
    super.key,
    required this.careRecipientId,
    required this.recap,
    required this.openRecapUrl,
  });

  final String careRecipientId;
  final RecapUseCases recap;
  final RecapUrlOpener openRecapUrl;

  @override
  State<MonthlyRecapCard> createState() => _MonthlyRecapCardState();
}

class _MonthlyRecapCardState extends State<MonthlyRecapCard> {
  late final RecapController _controller;
  Future<void>? _pendingLoad;
  bool _loading = true;
  bool _loadFailed = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _controller = RecapController(widget.recap);
    _load();
  }

  @override
  void dispose() {
    if (_pendingLoad == null) {
      _controller.dispose();
    } else {
      // Un chargement en vol notifiera à sa fin.
      _pendingLoad!.whenComplete(_controller.dispose);
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    _pendingLoad = _controller.loadRecaps(widget.careRecipientId);
    await _pendingLoad;
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadFailed = _controller.error != null;
    });
  }

  Future<void> _open(MonthlyRecap recap) async {
    if (_opening) return;
    setState(() {
      _opening = true;
    });
    await _controller.openRecap(recap, onOpenUrl: widget.openRecapUrl);
    if (!mounted) return;
    setState(() {
      _opening = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_loadFailed) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    monthlyRecapLoadErrorMessage,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh, size: 32),
                    label: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          );
        }

        if (_loading || _controller.recaps.isEmpty) {
          return const SizedBox.shrink();
        }

        final recaps = [..._controller.recaps]
          ..sort((a, b) => b.periodMonth.compareTo(a.periodMonth));
        final latest = recaps.first;
        final isOpening =
            _opening || _controller.openingPath == latest.storagePath;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Votre Carnet du mois',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(latest.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Période : ${latest.periodLabel}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: isOpening ? null : () => _open(latest),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                  ),
                  icon: isOpening
                      ? const SizedBox(
                          width: 32,
                          height: 32,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : const Icon(Icons.picture_as_pdf, size: 32),
                  label: const Text('Ouvrir mon Carnet du mois'),
                ),
                if (_controller.notice != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _controller.notice!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
