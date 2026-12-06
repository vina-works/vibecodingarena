import 'package:flutter/material.dart';
import 'package:vca_recap/vca_recap.dart';
import 'package:vca_shared/vca_shared.dart';

/// Ouvre l'adresse d'un PDF. Rend `false` si rien n'a pu l'afficher.
typedef OpenRecapUrl = Future<bool> Function(String url);

// Les messages d'erreur de `vca_recap` sont écrits pour l'Espace partenaire
// (tutoiement, génération) : on ne les montre jamais ici. Chaque échec devient
// une de ces phrases, au vouvoiement.
const _unavailableMessage =
    "Votre carnet n'est pas disponible pour le moment. "
    'Réessayez dans un instant.';
const _openFailedMessage =
    "Votre carnet n'a pas pu s'ouvrir. Réessayez dans un instant.";

enum _Phase { loading, ready, empty, failed }

/// L'espace au-dessus de la carte : il disparaît avec elle quand il n'y a pas de carnet.
const _gap = EdgeInsets.only(top: 24);

/// Accès de la personne aidée à son dernier Carnet du mois : le mois couvert et
/// un grand bouton qui ouvre le PDF en un appui. Aucune génération, aucun
/// choix de mois : la base ne rend de toute façon que les carnets de la
/// personne liée, et on ne garde ici que le plus récent.
class LatestMonthlyRecapCard extends StatefulWidget {
  const LatestMonthlyRecapCard({
    super.key,
    required this.careRecipientId,
    required this.listMonthlyRecaps,
    required this.getRecapDownloadUrl,
    required this.openUrl,
  });

  final String careRecipientId;
  final ListMonthlyRecaps listMonthlyRecaps;
  final GetRecapDownloadUrl getRecapDownloadUrl;
  final OpenRecapUrl openUrl;

  @override
  State<LatestMonthlyRecapCard> createState() => _LatestMonthlyRecapCardState();
}

class _LatestMonthlyRecapCardState extends State<LatestMonthlyRecapCard> {
  _Phase _phase = _Phase.loading;
  MonthlyRecap? _latest;
  bool _opening = false;
  String? _openError;

  /// Numéro du chargement en cours : une réponse arrivée après un changement
  /// de personne liée n'est plus la bonne et se perd.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LatestMonthlyRecapCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.careRecipientId != widget.careRecipientId) _load();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final careRecipientId = widget.careRecipientId;
    setState(() {
      _phase = _Phase.loading;
      _latest = null;
      _opening = false;
      _openError = null;
    });
    final res = await widget.listMonthlyRecaps(
      careRecipientId: careRecipientId,
    );
    if (!mounted || generation != _generation) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          // On ne garde que les carnets de la personne liée, et on ne compte
          // pas sur l'ordre de la liste pour trouver le plus récent.
          final mine = value.where((r) => r.careRecipientId == careRecipientId);
          if (mine.isEmpty) {
            _phase = _Phase.empty;
          } else {
            _latest = mine.reduce(
              (a, b) => a.periodMonth.compareTo(b.periodMonth) >= 0 ? a : b,
            );
            _phase = _Phase.ready;
          }
        case Err():
          _phase = _Phase.failed;
      }
    });
  }

  Future<void> _open() async {
    final recap = _latest;
    if (recap == null || _opening) return;
    final generation = _generation;
    setState(() {
      _opening = true;
      _openError = null;
    });
    final res = await widget.getRecapDownloadUrl(
      storagePath: recap.storagePath,
    );
    var opened = false;
    if (res case Ok(:final value)) {
      try {
        opened = await widget.openUrl(value);
      } catch (_) {
        opened = false;
      }
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _opening = false;
      _openError = opened ? null : _openFailedMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textStyle = theme.textTheme.titleLarge;
    final errorStyle = textStyle?.copyWith(color: theme.colorScheme.error);

    Widget message(String text, {TextStyle? style}) => Semantics(
      liveRegion: true,
      child: Text(text, textAlign: TextAlign.center, style: style ?? textStyle),
    );

    switch (_phase) {
      case _Phase.loading:
        return Padding(
          padding: _gap,
          child: Semantics(
            label: 'Chargement de votre carnet',
            child: const Center(child: CircularProgressIndicator()),
          ),
        );
      case _Phase.failed:
        return Padding(
          padding: _gap,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            message(_unavailableMessage, style: errorStyle),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 32),
              label: const Text('Réessayer'),
            ),
          ],
          ),
        );
      case _Phase.empty:
        // Rien à montrer tant qu'aucun carnet n'existe : l'accueil garde sa place.
        return const SizedBox.shrink();
      case _Phase.ready:
        final recap = _latest!;
        return Padding(
          padding: _gap,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Votre carnet du mois',
                textAlign: TextAlign.center,
                style: textStyle?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              recap.periodLabel,
              textAlign: TextAlign.center,
              style: textStyle,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _opening ? null : _open,
              icon: const Icon(Icons.menu_book, size: 32),
              label: const Text('Ouvrir mon carnet'),
            ),
            if (_openError case final error?) ...[
              const SizedBox(height: 16),
              message(error, style: errorStyle),
            ],
          ],
          ),
        );
    }
  }
}
