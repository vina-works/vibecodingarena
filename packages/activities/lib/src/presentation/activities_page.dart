import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/activity.dart';
import '../domain/usecases/list_activities.dart';
import 'activity_labels.dart';

/// Écran Activités : les activités à venir des structures, avec une recherche par mot.
class ActivitiesPage extends StatefulWidget {
  const ActivitiesPage({super.key, required this.careRecipientId, required this.listActivities});

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  /// La liste ne dépend pas d'elle : elle servira à proposer une activité (FAM-14).
  final String? careRecipientId;

  final ListActivities listActivities;

  @override
  State<ActivitiesPage> createState() => _ActivitiesPageState();
}

class _ActivitiesPageState extends State<ActivitiesPage> {
  /// Null pendant le chargement.
  Result<List<Activity>>? _result;
  String _word = '';

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  void _retry() {
    setState(() => _result = null);
    _fetch();
  }

  Future<void> _fetch() async {
    final result = await widget.listActivities();
    if (!mounted) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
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
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Chargement des activités'),
      );
    }
    return result.when(
      ok: (all) {
        if (all.isEmpty) {
          return const _Message(
            text: "Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement.",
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
