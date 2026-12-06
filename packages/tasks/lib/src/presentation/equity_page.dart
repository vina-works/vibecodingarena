import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/equity_counter.dart';
import '../domain/usecases/get_equity_counter.dart';
import 'task_labels.dart';

/// Onglet Équité de l'app Famille : le temps donné et l'argent avancé par
/// chaque membre du cercle, ce mois-ci ou sur l'année. Une couleur par aidant,
/// la même dans les deux jauges et sur la pastille de son prénom.
class EquityPage extends StatefulWidget {
  const EquityPage({
    super.key,
    required this.careRecipientId,
    required this.getEquityCounter,
    required this.currentUserId,
    this.now = DateTime.now,
  });

  final String careRecipientId;
  final GetEquityCounter getEquityCounter;

  /// Pour écrire « Toi » à la place de son propre pseudo.
  final String? Function() currentUserId;

  /// Le jour qui fixe le mois et l'année montrés.
  final DateTime Function() now;

  @override
  State<EquityPage> createState() => _EquityPageState();
}

class _EquityPageState extends State<EquityPage> {
  Result<EquityCounter?>? _result;
  bool _year = false;

  /// Numéro du dernier chargement : seule sa réponse s'affiche.
  int _loads = 0;

  /// Le membre dont on regarde la part ; null pour tout le cercle.
  String? _selected;

  EquityPeriod get _period =>
      _year ? EquityPeriod.year(widget.now()) : EquityPeriod.month(widget.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EquityPage old) {
    super.didUpdateWidget(old);
    if (old.careRecipientId != widget.careRecipientId) _load();
  }

  Future<void> _load() async {
    final load = ++_loads;
    setState(() => _result = null);
    final result = await widget.getEquityCounter(widget.careRecipientId, period: _period);
    // Une réponse pour un proche ou une période qu'on a quittés ne s'affiche pas.
    if (!mounted || load != _loads) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Ce mois-ci')),
            ButtonSegment(value: true, label: Text('Sur 1 an')),
          ],
          selected: {_year},
          showSelectedIcon: false,
          onSelectionChanged: (s) {
            _year = s.first;
            _load();
          },
        ),
        const SizedBox(height: 16),
        if (result == null)
          const Center(
            child: CircularProgressIndicator(semanticsLabel: "Chargement du compteur d'équité"),
          )
        else
          ...result.when(
            ok: (counter) => counter == null
                ? [const _Message("Reconnecte-toi pour voir le compteur d'équité.")]
                : _content(counter),
            err: (error) => [
              _Message(
                error.message,
                liveRegion: true,
                action: TextButton(onPressed: _load, child: const Text('Réessayer')),
              ),
            ],
          ),
      ],
    );
  }

  List<Widget> _content(EquityCounter counter) {
    if (counter.shares.every((s) => s.doneTasks == 0 && s.paidCents == 0)) {
      return [
        const _Message(
          "Rien encore sur cette période : le temps donné et l'argent avancé "
          "s'afficheront ici.",
        ),
      ];
    }
    final minutes = counter.shares.fold(0, (sum, s) => sum + s.minutes);
    final cents = counter.shares.fold(0, (sum, s) => sum + s.paidCents);
    final missing = switch (counter.withoutDuration) {
      0 => null,
      1 => '1 tâche faite sans heure de fin : comptée sans durée.',
      final n => '$n tâches faites sans heure de fin : comptées sans durée.',
    };
    if (_year) {
      final scheme = Theme.of(context).colorScheme;
      return [
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'En ${_period.year} : ${_hours(minutes)} et ${_euros(cents)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer),
            ),
          ),
        ),
        if (missing != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(missing)),
        for (final (title, peak, values, format) in [
          ('Heures par mois', 'Mois le plus chargé', counter.monthlyMinutes, _hours),
          ('Euros par mois', 'Mois le plus cher', counter.monthlyCents, _euros),
        ]) ...[
          const SizedBox(height: 12),
          _MonthBars(title, peak, values, format, year: _period.year, current: widget.now().month),
        ],
      ];
    }
    final couleurs = Theme.of(context).extension<SimoneCouleurs>();
    final scheme = Theme.of(context).colorScheme;
    final me = widget.currentUserId();
    // Le rang dans le cercle (ordre d'arrivée) donne la couleur : elle ne
    // change pas d'une jauge à l'autre, ni quand les chiffres bougent.
    final members = [
      for (final (i, share) in counter.shares.indexed)
        (
          share: share,
          label: equityShareLabel(share, currentUserId: me),
          color: couleurs?.aidant(i + 1) ?? scheme.primary,
        ),
    ];
    final selected = members.where((m) => m.share.profileId == _selected).firstOrNull;
    final off = couleurs?.aidantEteint ?? scheme.surfaceContainerHighest;
    return [
      for (final (title, value, format, top, part, note) in [
        ('Temps donné', _minutesOf, _hours, 'Les plus présents', 'du temps du cercle', missing),
        ('Argent avancé', _centsOf, _euros, 'Les plus gros montants', 'des dépenses', null),
      ]) ...[
        _GaugeCard(
          title,
          members,
          value,
          format,
          selected: selected,
          off: off,
          top: top,
          part: part,
          note: note,
        ),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 4),
      Semantics(
        container: true,
        label: "Voir la part d'une personne",
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              label: const Text('Tout le cercle'),
              labelStyle: _chipLabel(scheme, selected == null),
              selected: selected == null,
              showCheckmark: false,
              onSelected: (_) => setState(() => _selected = null),
            ),
            for (final m in members)
              FilterChip(
                avatar: Container(
                  key: const ValueKey('pastille'),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: m.color,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: scheme.onSurface, width: 2),
                  ),
                ),
                label: Text(m.label),
                labelStyle: _chipLabel(scheme, selected == m),
                selected: selected == m,
                showCheckmark: false,
                onSelected: (on) => setState(() => _selected = on ? m.share.profileId : null),
              ),
          ],
        ),
      ),
    ];
  }
}

/// Le thème donne au fond d'une puce choisie `primaryContainer`, mais laisse
/// au texte la couleur Material par défaut (`onSecondaryContainer`), illisible
/// dessus : on la pose ici.
TextStyle _chipLabel(ColorScheme scheme, bool selected) =>
    TextStyle(color: selected ? scheme.onPrimaryContainer : scheme.onSurface);

typedef _Member = ({EquityShare share, String label, Color color});

int _minutesOf(EquityShare s) => s.minutes;
int _centsOf(EquityShare s) => s.paidCents;

/// Une jauge : le total (ou la part du membre choisi), une barre faite d'un
/// segment par membre dans l'ordre du cercle, puis une phrase qui la résume.
/// La barre est muette pour un lecteur d'écran : son libellé dit tout.
class _GaugeCard extends StatelessWidget {
  const _GaugeCard(
    this.title,
    this.members,
    this.value,
    this.format, {
    required this.selected,
    required this.off,
    required this.top,
    required this.part,
    this.note,
  });

  final String title;
  final List<_Member> members;
  final int Function(EquityShare) value;
  final String Function(int) format;
  final _Member? selected;
  final Color off;
  final String top;
  final String part;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final total = members.fold(0, (sum, m) => sum + value(m.share));
    final chosen = selected;
    final ranked = [...members.where((m) => value(m.share) > 0)]
      ..sort((a, b) => value(b.share) - value(a.share));
    final summary = chosen == null && ranked.isEmpty
        ? 'Rien sur cette période.'
        : chosen == null
        ? '$top : ${ranked.take(3).map((m) => '${m.label} ${format(value(m.share))}').join(', ')}.'
        : value(chosen.share) == 0
        ? 'Rien pour ${chosen.label} sur cette période.'
        : '${(value(chosen.share) * 100 / total).round()} % $part, sur ${format(total)}.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Semantics(
              liveRegion: true,
              child: Text(
                chosen == null ? format(total) : '${chosen.label} : ${format(value(chosen.share))}',
                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              label:
                  '$title : ${[for (final m in members)
                    if (value(m.share) > 0) '${m.label} ${format(value(m.share))}'].join(', ')}',
              child: ExcludeSemantics(
                child: Container(
                  height: 32,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardTheme.color ?? scheme.surface,
                    border: Border.all(color: scheme.onSurface, width: 3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 2,
                    children: [
                      for (final m in members)
                        if (value(m.share) > 0)
                          Expanded(
                            flex: value(m.share),
                            child: ColoredBox(
                              key: const ValueKey('jauge-segment'),
                              color: chosen == null || chosen == m ? m.color : off,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(summary),
            if (note case final note?) ...[const SizedBox(height: 4), Text(note)],
          ],
        ),
      ),
    );
  }
}

/// Douze barres, de janvier à décembre ; le mois en cours en encre. Un
/// lecteur d'écran lit les valeurs mois par mois.
class _MonthBars extends StatelessWidget {
  const _MonthBars(
    this.title,
    this.peak,
    this.values,
    this.format, {
    required this.year,
    required this.current,
  });

  final String title;
  final String peak;
  final List<int> values;
  final String Function(int) format;
  final int year;
  final int current;

  static const _months = [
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final months = values.length == 12 ? values : List.filled(12, 0);
    final max = months.fold(0, (a, b) => a > b ? a : b);
    final best = months.indexOf(max);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Semantics(
              label:
                  '$title, $year : '
                  '${[for (final (i, v) in months.indexed) '${_months[i]} ${format(v)}'].join(', ')}',
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    SizedBox(
                      height: 132,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 4,
                        children: [
                          for (final (i, v) in months.indexed)
                            Expanded(
                              child: Container(
                                height: max == 0 ? 2 : (132 * v / max).clamp(2, 132),
                                decoration: BoxDecoration(
                                  color: i + 1 == current ? scheme.onSurface : scheme.primary,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      spacing: 4,
                      children: [
                        for (final m in _months)
                          Expanded(
                            child: Text(
                              m[0].toUpperCase(),
                              textAlign: TextAlign.center,
                              style: text.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (max > 0) ...[
              const SizedBox(height: 8),
              Text('$peak : ${_months[best]} (${format(max)}).'),
            ],
          ],
        ),
      ),
    );
  }
}

/// Des minutes en heures, à la française : « 4 h 30 », « 3 h ».
String _hours(int minutes) {
  final rest = minutes % 60;
  return '${minutes ~/ 60}${_nbsp}h${rest == 0 ? '' : '$_nbsp${rest.toString().padLeft(2, '0')}'}';
}

/// Des centimes en euros : sans décimales quand le compte est rond (« 140 € »).
String _euros(int cents) => cents % 100 == 0
    ? '${amountLabel(cents / 100).split(',').first}$_nbsp€'
    : amountLabel(cents / 100);

/// Espace insécable : un chiffre ne se sépare pas de son unité en fin de ligne.
final _nbsp = String.fromCharCode(0xa0);

class _Message extends StatelessWidget {
  const _Message(this.text, {this.liveRegion = false, this.action});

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
