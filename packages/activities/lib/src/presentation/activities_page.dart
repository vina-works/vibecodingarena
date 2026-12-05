import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/activity.dart';
import '../domain/usecases/list_activities.dart';
import '../domain/usecases/list_past_activities.dart';
import 'activity_labels.dart';
import 'activity_photos_page.dart';

/// Écran Activités : les activités à venir des structures, avec une recherche par mot,
/// et les activités passées, dont on ouvre les photos d'un tap.
class ActivitiesPage extends StatefulWidget {
  const ActivitiesPage({
    super.key,
    required this.careRecipientId,
    required this.listActivities,
    required this.listPastActivities,
    this.photoBuilder = networkPhoto,
  });

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  /// La liste ne dépend pas d'elle : elle servira à proposer une activité (FAM-14).
  final String? careRecipientId;

  final ListActivities listActivities;
  final ListPastActivities listPastActivities;
  final PhotoBuilder photoBuilder;

  @override
  State<ActivitiesPage> createState() => _ActivitiesPageState();
}

enum _Period { upcoming, past }

class _ActivitiesPageState extends State<ActivitiesPage> {
  _Period _period = _Period.upcoming;

  /// Une liste par période, chargée la première fois qu'on l'affiche. Absente
  /// pendant le chargement.
  final Map<_Period, Result<List<Activity>>> _results = {};
  String _word = '';

  @override
  void initState() {
    super.initState();
    _fetch(_Period.upcoming);
  }

  void _show(_Period period) {
    setState(() => _period = period);
    if (!_results.containsKey(period)) _fetch(period);
  }

  void _retry() {
    setState(() => _results.remove(_period));
    _fetch(_period);
  }

  Future<void> _fetch(_Period period) async {
    final result = await switch (period) {
      _Period.upcoming => widget.listActivities(),
      _Period.past => widget.listPastActivities(),
    };
    if (!mounted) return;
    setState(() => _results[period] = result);
  }

  void _openPhotos(Activity activity) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ActivityPhotosPage(activity: activity, photoBuilder: widget.photoBuilder),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SegmentedButton<_Period>(
            segments: const [
              ButtonSegment(value: _Period.upcoming, label: Text('À venir')),
              ButtonSegment(value: _Period.past, label: Text('Passées')),
            ],
            selected: {_period},
            onSelectionChanged: (selection) => _show(selection.single),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Chercher une activité',
              hintText: 'Un mot du titre ou du thème',
              prefixIcon: Icon(Icons.search),
            ),
            textInputAction: TextInputAction.search,
            onChanged: (word) => setState(() => _word = word),
          ),
        ),
        Expanded(child: _content()),
      ],
    );
  }

  Widget _content() {
    final past = _period == _Period.past;
    final result = _results[_period];
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Chargement des activités'),
      );
    }
    return result.when(
      ok: (all) {
        if (all.isEmpty) {
          return _Message(
            text: past
                ? "Aucune activité n'est encore passée. Les photos arrivent après chaque activité."
                : "Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement.",
          );
        }
        final shown = filterByWord(all, _word);
        if (shown.isEmpty) {
          return const _Message(
            text: 'Aucune activité ne correspond à ta recherche. Essaie un autre mot.',
            liveRegion: true,
          );
        }
        return ListView.separated(
          itemCount: shown.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final a = shown[i];
            if (past) {
              return ListTile(
                title: Text(a.title),
                subtitle: Text('${startsAtLabel(a.startsAt)}, ${a.location}, ${photoCountLabel(a.photos.length)}'),
                trailing: const Icon(Icons.photo_library_outlined),
                onTap: () => _openPhotos(a),
              );
            }
            return ListTile(
              title: Text(a.title),
              subtitle: Text(
                '${startsAtLabel(a.startsAt)}, ${a.location}, ${capacityLabel(a.capacity)}',
              ),
            );
          },
        );
      },
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.liveRegion = false, this.action});

  final String text;
  final bool liveRegion;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: liveRegion,
              child: Text(text, textAlign: TextAlign.center),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
