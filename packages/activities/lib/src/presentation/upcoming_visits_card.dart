import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/upcoming_visit.dart';
import '../domain/usecases/cancel_visit.dart';
import '../domain/usecases/list_upcoming_visits.dart';

const _weekdays = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];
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

/// « jeudi 10 décembre à 15 h », « vendredi 11 décembre à 9 h 05 » : le jour en
/// toutes lettres, pour une personne qui ne lit pas une date « 10/12 ».
String formatVisitSlot(DateTime startsAt) {
  final weekday = _weekdays[startsAt.weekday - 1];
  final month = _months[startsAt.month - 1];
  final minutes = startsAt.minute == 0
      ? ''
      : ' ${startsAt.minute.toString().padLeft(2, '0')}';
  // « 1er » pour le premier du mois, comme on l'écrit et le dit en français.
  final day = startsAt.day == 1 ? '1er' : '${startsAt.day}';
  return '$weekday $day $month à ${startsAt.hour} h$minutes';
}

enum _Phase { loading, ready, failed }

/// L'espace au-dessus de la carte : il disparaît avec elle quand il n'y a aucune visite,
/// pour que l'accueil tienne sur l'écran sans rien de prévu.
const _gap = EdgeInsets.only(top: 24);

/// Les prochaines visites acceptées de la personne aidée (AIN-06, #36) : le
/// jour, l'heure et le prénom du visiteur. La réponse à une proposition se fait
/// dans le panneau des propositions, pas ici. Avec [cancelVisit], chaque visite
/// a un bouton « Annuler la visite » : un geste, puis une confirmation.
class UpcomingVisitsCard extends StatefulWidget {
  const UpcomingVisitsCard({
    super.key,
    required this.careRecipientId,
    required this.listUpcomingVisits,
    this.cancelVisit,
  });

  final String careRecipientId;
  final ListUpcomingVisits listUpcomingVisits;

  /// Absent : la carte reste en lecture seule.
  final CancelVisit? cancelVisit;

  @override
  State<UpcomingVisitsCard> createState() => _UpcomingVisitsCardState();
}

class _UpcomingVisitsCardState extends State<UpcomingVisitsCard> {
  _Phase _phase = _Phase.loading;
  List<UpcomingVisit> _visits = const [];
  String _error = '';

  /// Le refus de la base à la dernière annulation, montré sous la carte.
  String? _cancelError;

  /// La phrase qui confirme la dernière annulation réussie. Elle reste
  /// affichée même quand il n'y a plus aucune visite, pour qu'un geste ne se
  /// termine pas sur une carte qui disparaît sans un mot.
  String? _notice;

  /// Pendant l'envoi, aucun second bouton ne part.
  bool _cancelling = false;

  /// Une réponse arrivée après un changement de personne liée se perd.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(UpcomingVisitsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.careRecipientId != widget.careRecipientId) _load();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  /// Relit la liste. Avec [quiet], la carte reste affichée pendant la lecture
  /// et un échec garde la liste actuelle : utile après une annulation réussie,
  /// où la liste locale est déjà juste.
  Future<void> _load({bool quiet = false}) async {
    final generation = ++_generation;
    if (!quiet) {
      setState(() {
        _phase = _Phase.loading;
        _notice = null;
      });
    }
    final res = await widget.listUpcomingVisits(
      careRecipientId: widget.careRecipientId,
    );
    if (!mounted || generation != _generation) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          _visits = value;
          _phase = _Phase.ready;
        case Err(:final error):
          if (quiet) return;
          _error = error.message;
          _phase = _Phase.failed;
      }
    });
  }

  Future<void> _cancel(UpcomingVisit visit) async {
    final cancelVisit = widget.cancelVisit;
    if (cancelVisit == null || _cancelling) return;
    final confirmed = await showDialog<bool>(
      context: context,
      // Les boutons sont dans le contenu et non dans `actions` : seul le contenu
      // défile. À 200 % de texte, des `actions` fixes sortiraient de l'écran et
      // « Oui, annuler » ne s'atteindrait plus.
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          'Annuler cette visite ?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${visit.title}, ${formatVisitSlot(visit.startsAt)}.',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            // Garder la visite est le geste sûr : c'est le bouton le plus visible.
            FilledButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Garder la visite'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Oui, annuler'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final generation = _generation;
    setState(() {
      _cancelling = true;
      _cancelError = null;
      _notice = null;
    });
    final res = await cancelVisit(registrationId: visit.registrationId);
    if (!mounted) return;
    // La personne liée a changé pendant l'envoi : `_load` a déjà repris la
    // main, mais les boutons ne doivent pas rester bloqués.
    if (generation != _generation) {
      setState(() => _cancelling = false);
      return;
    }
    switch (res) {
      case Ok():
        // La visite part de la liste tout de suite : la relecture qui suit ne
        // fait que confirmer, et son échec ne dit pas « vos visites n'ont pas
        // pu se charger » alors que l'annulation a réussi.
        setState(() {
          _cancelling = false;
          _visits = [
            for (final v in _visits)
              if (v.registrationId != visit.registrationId) v,
          ];
          _notice = 'La visite est annulée.';
        });
        await _load(quiet: true);
      case Err(:final error):
        setState(() {
          _cancelling = false;
          _cancelError = error.message;
        });
        // « N'existe plus » ou « déjà passée » : la liste affichée est périmée.
        // Sans relecture, la visite resterait avec le même refus à chaque essai.
        if (error.code == AppErrorCode.notFound ||
            error.code == AppErrorCode.validation) {
          await _load();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.titleLarge;

    switch (_phase) {
      case _Phase.loading:
        return Padding(
          padding: _gap,
          child: Semantics(
            label: 'Chargement de vos visites',
            child: const Center(child: CircularProgressIndicator()),
          ),
        );
      case _Phase.failed:
        return Padding(
          padding: _gap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  _error,
                  textAlign: TextAlign.center,
                  style: body?.copyWith(color: theme.colorScheme.error),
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
        );
      case _Phase.ready:
        // Rien de prévu : la carte disparaît, comme celle du Carnet du mois.
        if (_visits.isEmpty) {
          final notice = _notice;
          if (notice == null) return const SizedBox.shrink();
          return Padding(
            padding: _gap,
            child: Semantics(
              liveRegion: true,
              child: Text(
                notice,
                textAlign: TextAlign.center,
                style: body?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          );
        }
        return Padding(
          padding: _gap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Prochaines visites',
                  textAlign: TextAlign.center,
                  style: body?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              for (final visit in _visits)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    container: true,
                    child: Column(
                      children: [
                        Text(
                          visit.title,
                          textAlign: TextAlign.center,
                          style: body?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          formatVisitSlot(visit.startsAt),
                          textAlign: TextAlign.center,
                          style: body,
                        ),
                        if (visit.location.isNotEmpty)
                          Text(
                            visit.location,
                            textAlign: TextAlign.center,
                            style: body,
                          ),
                        if (widget.cancelVisit != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: FilledButton(
                              onPressed: _cancelling
                                  ? null
                                  : () => _cancel(visit),
                              // Deux visites, deux boutons : le lecteur d'écran
                              // dit laquelle chacun annule. L'étiquette est sur
                              // le texte, pour que le bouton garde son action.
                              child: Semantics(
                                label:
                                    'Annuler la visite, ${visit.title}, '
                                    '${formatVisitSlot(visit.startsAt)}',
                                excludeSemantics: true,
                                child: const Text('Annuler la visite'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_cancelling)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Annulation en cours…',
                      textAlign: TextAlign.center,
                      style: body,
                    ),
                  ),
                ),
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _notice!,
                      textAlign: TextAlign.center,
                      style: body?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              if (_cancelError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _cancelError!,
                      textAlign: TextAlign.center,
                      style: body?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                ),
            ],
          ),
        );
    }
  }
}
