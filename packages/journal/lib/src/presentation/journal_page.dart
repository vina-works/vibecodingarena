import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/journal_entry.dart';
import '../domain/usecases/list_journal_entries.dart';

/// Écran Journal : les nouvelles publiées par l'EHPAD sur la personne aidée,
/// la plus récente en haut.
class JournalPage extends StatefulWidget {
  const JournalPage({super.key, required this.careRecipientId, required this.listJournalEntries});

  /// La personne aidée choisie dans l'onglet Cercle.
  final String careRecipientId;

  final ListJournalEntries listJournalEntries;

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  /// Null pendant le chargement.
  Result<List<JournalEntry>>? _result;

  /// Numéro du dernier chargement lancé. Une réponse plus ancienne arrive
  /// parfois après : on l'ignore pour ne pas montrer le journal d'un autre proche.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(JournalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // L'onglet reste monté (IndexedStack) : changer de proche doit recharger.
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _result = null;
      _fetch();
    }
  }

  void _retry() {
    setState(() => _result = null);
    _fetch();
  }

  Future<void> _fetch() async {
    final request = ++_request;
    final result = await widget.listJournalEntries(careRecipientId: widget.careRecipientId);
    if (!mounted || request != _request) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Chargement du journal'),
      );
    }
    return result.when(
      ok: (entries) => entries.isEmpty
          ? const _Message(text: "L'EHPAD n'a encore rien publié sur ce proche.")
          : ListView.separated(
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _EntryTile(entry: entries[i]),
            ),
      err: (error) => _Message(
        text: error.message,
        liveRegion: true,
        action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final JournalEntry entry;

  @override
  Widget build(BuildContext context) {
    final mood = entry.mood;
    final meal = entry.meal;
    return ListTile(
      title: Text(entryDateLabel(entry.entryDate)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entry.content),
          if (mood != null) Text('Humeur : $mood'),
          if (meal != null) Text('Repas : $meal'),
        ],
      ),
    );
  }
}

const _months = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
    'septembre', 'octobre', 'novembre', 'décembre'];

/// Jour de l'entrée, par exemple « Le 5 décembre 2026 ». La date n'a pas d'heure :
/// on la lit telle quelle, sans conversion de fuseau.
/// Écrite à la main pour ne pas ajouter de dépendance au package.
String entryDateLabel(DateTime date) => 'Le ${date.day} ${_months[date.month - 1]} ${date.year}';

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
