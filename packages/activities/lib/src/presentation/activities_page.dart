import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/activity.dart';
import '../domain/entities/suggestion_criteria.dart';
import '../domain/usecases/list_activities.dart';
import '../domain/usecases/list_my_pending_visits.dart';
import '../domain/usecases/list_past_activities.dart';
import '../domain/usecases/load_suggestion_criteria.dart';
import '../domain/usecases/propose_activity.dart';
import '../domain/usecases/propose_visit.dart';
import '../domain/usecases/suggest_activities.dart';
import '../domain/usecases/withdraw_visit.dart';
import 'activity_card.dart';
import 'activity_photos_page.dart';
import 'my_pending_visits_section.dart';
import 'propose_visit_dialog.dart';

/// Écran Activités : les activités à venir des structures, en cartes comme la maquette
/// `aidant-activites.html`, avec une recherche par mot,
/// des suggestions selon les centres d'intérêt et la ville du proche, et un bouton
/// pour les proposer à son proche ; les activités passées, dont on ouvre les photos d'un tap.
class ActivitiesPage extends StatefulWidget {
  const ActivitiesPage({
    super.key,
    required this.careRecipientId,
    required this.listActivities,
    required this.listPastActivities,
    required this.proposeActivity,
    this.proposeVisit,
    this.listMyPendingVisits,
    this.withdrawVisit,
    this.loadSuggestionCriteria,
    this.photoBuilder = networkPhoto,
    this.now = DateTime.now,
  });

  /// La personne aidée choisie dans l'onglet Cercle, null tant qu'aucune ne l'est.
  /// La liste ne dépend pas d'elle ; sans elle, on ne peut rien proposer ni suggérer.
  final String? careRecipientId;

  final ListActivities listActivities;
  final ListPastActivities listPastActivities;
  final ProposeActivity proposeActivity;

  /// Null : l'écran ne propose pas de visite.
  final ProposeVisit? proposeVisit;

  /// Les deux ensemble : la section « Mes visites proposées » et son retrait.
  /// Null : l'écran ne la montre pas.
  final ListMyPendingVisits? listMyPendingVisits;
  final WithdrawVisit? withdrawVisit;

  /// Null : l'écran ne montre pas de suggestions.
  final LoadSuggestionCriteria? loadSuggestionCriteria;
  final PhotoBuilder photoBuilder;

  /// Pour dire qu'une activité est en cours. Injectable pour que les tests figent l'heure.
  final DateTime Function() now;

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

  /// Activités qu'on sait déjà proposées au proche affiché : envoyées depuis
  /// cet écran, ou refusées par la base comme doublon.
  final Set<String> _proposed = {};

  /// Activités dont la proposition est en cours d'envoi.
  final Set<String> _sending = {};

  /// Monte à chaque visite envoyée, pour que « Mes visites proposées » se relise.
  int _visitsSent = 0;

  /// Les centres d'intérêt et la ville du proche affiché. Absents pendant le chargement.
  Result<SuggestionCriteria>? _criteria;

  @override
  void initState() {
    super.initState();
    _fetch(_Period.upcoming);
    _fetchCriteria();
  }

  @override
  void didUpdateWidget(ActivitiesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Ce qu'on savait valait pour l'ancien proche.
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _proposed.clear();
      _sending.clear();
      _fetchCriteria();
    }
  }

  Future<void> _fetchCriteria() async {
    final careRecipientId = widget.careRecipientId;
    final load = widget.loadSuggestionCriteria;
    // Sans setState : initState et didUpdateWidget sont suivis d'un build, et
    // _refreshCriteria en demande un.
    _criteria = null;
    if (careRecipientId == null || load == null) return;
    final result = await load(careRecipientId);
    // Une réponse arrivée après un changement de proche ne vaut pas pour le nouveau.
    if (!mounted || widget.careRecipientId != careRecipientId) return;
    setState(() => _criteria = result);
  }

  Future<void> _propose(Activity activity) async {
    final careRecipientId = widget.careRecipientId;
    if (careRecipientId == null) return;
    setState(() => _sending.add(activity.id));
    final result = await widget.proposeActivity(activityId: activity.id, careRecipientId: careRecipientId);
    if (!mounted) return;
    // Une réponse arrivée après un changement de proche ne touche pas l'écran du nouveau.
    if (widget.careRecipientId == careRecipientId) {
      setState(() {
        _sending.remove(activity.id);
        final proposed = result.when(ok: (_) => true, err: (e) => e.code == AppErrorCode.conflict);
        if (proposed) _proposed.add(activity.id);
      });
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(result.when(ok: (_) => 'Proposition envoyée.', err: (error) => error.message)),
    ));
  }

  Future<void> _proposeVisit() async {
    final careRecipientId = widget.careRecipientId;
    final proposeVisit = widget.proposeVisit;
    if (careRecipientId == null || proposeVisit == null) return;
    // Un tap à côté ne ferme pas la boîte : l'aidant perdrait sa saisie, et
    // pendant l'envoi il ne verrait ni la confirmation ni l'erreur.
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProposeVisitDialog(
        careRecipientId: careRecipientId,
        proposeVisit: proposeVisit,
        now: widget.now,
      ),
    );
    if (sent != true || !mounted) return;
    setState(() => _visitsSent++);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Proposition de visite envoyée.')),
    );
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
        if (widget.proposeVisit != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: widget.careRecipientId == null ? null : _proposeVisit,
                icon: const Icon(Icons.home_outlined),
                label: const Text('Proposer une visite'),
              ),
            ),
          ),
        if (widget.listMyPendingVisits != null &&
            widget.withdrawVisit != null &&
            widget.careRecipientId != null)
          MyPendingVisitsSection(
            careRecipientId: widget.careRecipientId!,
            listMyPendingVisits: widget.listMyPendingVisits!,
            withdrawVisit: widget.withdrawVisit!,
            reloadKey: _visitsSent,
          ),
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
    return RefreshIndicator(
      onRefresh: () => _fetch(_period),
      child: result.when(
        ok: (all) {
          if (all.isEmpty) {
            return _scrollable(
              _Message(
                text: past
                    ? "Aucune activité n'est encore passée. Les photos arrivent après chaque activité."
                    : "Aucune activité n'est prévue pour le moment. Reviens bientôt, les structures en publient régulièrement.",
              ),
            );
          }
          final shown = filterByWord(all, _word);
          final now = widget.now();
          if (shown.isEmpty) {
            return _scrollable(
              const _Message(
                text: 'Aucune activité ne correspond à ta recherche. Essaie un autre mot.',
                liveRegion: true,
              ),
            );
          }
          // Pendant une recherche, on montre ce qui est cherché, pas les suggestions.
          final suggestions = past || _word.trim().isNotEmpty ? const <Widget>[] : _suggestions(all, now);
          // Construit à la demande (#137) : les dizaines d'activités d'un
          // écran ne doivent pas être bâties à l'ouverture. Les suggestions
          // gardent leur place en tête de liste.
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: suggestions.length + shown.length,
            itemBuilder: (context, index) {
              if (index < suggestions.length) return suggestions[index];
              final a = shown[index - suggestions.length];
              return _spaced(past ? _pastCard(a, now) : _upcomingCard(a, now));
            },
          );
        },
        err: (error) => _scrollable(
          _Message(
            text: error.message,
            liveRegion: true,
            action: TextButton(onPressed: _retry, child: const Text('Réessayer')),
          ),
        ),
      ),
    );
  }

  /// Défilable qui remplit la hauteur pour que le geste de rafraîchissement
  /// parte même quand l'écran n'a pas de lignes à tirer.
  Widget _scrollable(Widget child) => CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: child,
          ),
        ],
      );

  /// L'écart entre deux cartes de la liste.
  Widget _spaced(Widget card) => Padding(padding: const EdgeInsets.only(bottom: 12), child: card);

  Widget _pastCard(Activity a, DateTime now) => ActivityCard(
        activity: a,
        now: now,
        photoBuilder: widget.photoBuilder,
        past: true,
        onTap: () => _openPhotos(a),
      );

  Widget _upcomingCard(Activity a, DateTime now) => ActivityCard(
        activity: a,
        now: now,
        photoBuilder: widget.photoBuilder,
        action: _proposeAction(a),
      );

  void _refreshCriteria() {
    // _fetchCriteria remet les critères à null avant son premier await : le build
    // demandé ici montre donc le chargement.
    _fetchCriteria();
    setState(() {});
  }

  /// La section « Suggestions pour ton proche » au-dessus de la liste, l'invitation
  /// à renseigner sa ville ou ses centres d'intérêt, ou rien : sans proche,
  /// pendant le chargement, ou quand aucune activité ne correspond.
  List<Widget> _suggestions(List<Activity> upcoming, DateTime now) {
    final criteria = _criteria;
    if (widget.careRecipientId == null || criteria == null) return const [];
    return criteria.when(
      ok: (criteria) {
        if (criteria.isEmpty) {
          return [
            _SuggestionNote(
              text: 'Renseigne la ville ou les centres d\'intérêt de ton proche dans l\'onglet '
                  'Cercle pour voir ici des activités qui lui correspondent.',
              action: TextButton(onPressed: _refreshCriteria, child: const Text('Actualiser')),
            ),
          ];
        }
        final suggested = suggestActivities(upcoming, criteria);
        if (suggested.isEmpty) return const [];
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              header: true,
              child: Text('Suggestions pour ton proche', style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          for (final a in suggested) _spaced(_upcomingCard(a, now)),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
            child: Semantics(
              header: true,
              child: Text('Toutes les activités', style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
        ];
      },
      err: (error) => [
        _SuggestionNote(
          text: error.message,
          liveRegion: true,
          action: TextButton(onPressed: _refreshCriteria, child: const Text('Réessayer')),
        ),
      ],
    );
  }

  /// Le bouton « Proposer à mon proche », ou « Déjà proposée » quand on le sait.
  Widget _proposeAction(Activity activity) {
    if (_proposed.contains(activity.id)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline),
            SizedBox(width: 8),
            Expanded(child: Text('Déjà proposée')),
          ],
        ),
      );
    }
    final enabled = widget.careRecipientId != null && !_sending.contains(activity.id);
    return FilledButton(
      onPressed: enabled ? () => _propose(activity) : null,
      child: const Text('Proposer à mon proche'),
    );
  }
}

/// Une phrase au-dessus de la liste, avec un bouton : elle ne remplace pas la liste.
class _SuggestionNote extends StatelessWidget {
  const _SuggestionNote({required this.text, required this.action, this.liveRegion = false});

  final String text;
  final Widget action;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: liveRegion, child: Text(text)),
          action,
        ],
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
