import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/equity_counter.dart';
import '../domain/usecases/get_equity_counter.dart';
import 'task_labels.dart';

/// Onglet Équité de l'app Famille : qui fait quoi, qui paie quoi, pour tout le
/// cercle. Deux jauges, une couleur par aidant, la même dans les deux.
class EquityPage extends StatefulWidget {
  const EquityPage({
    super.key,
    required this.careRecipientId,
    required this.getEquityCounter,
    required this.currentUserId,
  });

  final String careRecipientId;
  final GetEquityCounter getEquityCounter;

  /// Pour écrire « Toi » à la place de son propre pseudo.
  final String? Function() currentUserId;

  @override
  State<EquityPage> createState() => _EquityPageState();
}

class _EquityPageState extends State<EquityPage> {
  Result<EquityCounter?>? _result;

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
    final id = widget.careRecipientId;
    setState(() => _result = null);
    final result = await widget.getEquityCounter(id);
    // Une réponse pour un proche qu'on a quitté entre-temps ne s'affiche pas.
    if (!mounted || id != widget.careRecipientId) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: "Chargement du compteur d'équité",
        ),
      );
    }
    return result.when(
      ok: (counter) => counter == null
          ? const _Message("Reconnecte-toi pour voir le compteur d'équité.")
          : _content(counter),
      err: (error) => _Message(
        error.message,
        liveRegion: true,
        action: TextButton(onPressed: _load, child: const Text('Réessayer')),
      ),
    );
  }

  Widget _content(EquityCounter counter) {
    final couleurs = Theme.of(context).extension<SimoneCouleurs>();
    final primary = Theme.of(context).colorScheme.primary;
    final me = widget.currentUserId();
    // Le rang dans le cercle (ordre du compteur) donne la couleur : elle ne
    // change pas d'une jauge à l'autre, ni quand les chiffres bougent.
    final members = [
      for (final (i, share) in counter.shares.indexed)
        (
          share: share,
          label: equityShareLabel(share, currentUserId: me),
          color: couleurs?.aidant(i + 1) ?? primary,
        ),
    ];
    final nothing = counter.shares.every(
      (s) => s.doneTasks == 0 && s.paidCents == 0,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Semantics(
          header: true,
          child: Text(
            'Équité du cercle',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Les tâches faites et les dépenses payées par chaque membre du cercle.',
        ),
        const SizedBox(height: 16),
        if (nothing)
          const Text(
            "Rien encore : les tâches faites et les dépenses payées s'afficheront ici.",
          )
        else ...[
          _Gauge(
            title: 'Tâches faites',
            parts: [
              for (final m in members) (m.label, m.share.doneTasks, m.color),
            ],
            format: (n) => '$n',
          ),
          const SizedBox(height: 16),
          _Gauge(
            title: 'Argent avancé',
            parts: [
              for (final m in members) (m.label, m.share.paidCents, m.color),
            ],
            format: (cents) => amountLabel(cents / 100),
          ),
        ],
      ],
    );
  }
}

/// Une jauge : le total, une barre faite d'un segment par membre, puis la
/// légende, le plus présent en premier. La légende porte l'information : la
/// barre est muette pour un lecteur d'écran.
class _Gauge extends StatelessWidget {
  const _Gauge({
    required this.title,
    required this.parts,
    required this.format,
  });

  final String title;
  final List<(String, int, Color)> parts;
  final String Function(int) format;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = parts.fold(0, (sum, p) => sum + p.$2);
    // Tri stable à la main : à égalité, l'ordre du cercle.
    final ranked = [...parts.indexed]
      ..sort((a, b) => b.$2.$2 != a.$2.$2 ? b.$2.$2 - a.$2.$2 : a.$1 - b.$1);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            Text(
              format(total),
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (total > 0)
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 24,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (_, (_, value, color)) in ranked)
                          if (value > 0)
                            Expanded(
                              flex: value,
                              child: ColoredBox(
                                key: const ValueKey('jauge-segment'),
                                color: color,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            for (final (_, (label, value, color)) in ranked)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 16),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('$label : ${format(value)}')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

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
