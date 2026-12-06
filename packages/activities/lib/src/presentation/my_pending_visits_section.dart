import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/pending_visit.dart';
import '../domain/usecases/list_my_pending_visits.dart';
import '../domain/usecases/withdraw_visit.dart';
import 'upcoming_visits_card.dart' show formatVisitSlot;

/// « Mes visites proposées » : les visites que l'aidant a envoyées et auxquelles
/// la personne aidée n'a pas encore répondu, chacune avec un bouton « Retirer ».
/// La section disparaît quand il n'y en a aucune. Changer [reloadKey] la relit
/// (après l'envoi d'une nouvelle visite).
class MyPendingVisitsSection extends StatefulWidget {
  const MyPendingVisitsSection({
    super.key,
    required this.careRecipientId,
    required this.listMyPendingVisits,
    required this.withdrawVisit,
    this.reloadKey = 0,
  });

  final String careRecipientId;
  final ListMyPendingVisits listMyPendingVisits;
  final WithdrawVisit withdrawVisit;
  final int reloadKey;

  @override
  State<MyPendingVisitsSection> createState() => _MyPendingVisitsSectionState();
}

class _MyPendingVisitsSectionState extends State<MyPendingVisitsSection> {
  Result<List<PendingVisit>>? _result;
  bool _busy = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyPendingVisitsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.careRecipientId != widget.careRecipientId ||
        oldWidget.reloadKey != widget.reloadKey) {
      // La liste de l'ancien proche ne reste pas affichée pendant la relecture.
      if (oldWidget.careRecipientId != widget.careRecipientId) _result = null;
      _load();
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final res = await widget.listMyPendingVisits(
      careRecipientId: widget.careRecipientId,
    );
    if (!mounted || generation != _generation) return;
    setState(() => _result = res);
  }

  Future<void> _withdraw(PendingVisit visit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer cette visite ?'),
        content: Text('${formatVisitSlot(visit.startsAt)}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Garder la visite'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Oui, retirer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    final res = await widget.withdrawVisit(activityId: visit.activityId);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          res.when(ok: (_) => 'Visite retirée.', err: (error) => error.message),
        ),
      ),
    );
    // Même refusée (« déjà répondu », « n'existe plus »), la liste affichée
    // est périmée : on la relit.
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result == null) return const SizedBox.shrink();
    return result.when(
      ok: (visits) {
        if (visits.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Mes visites proposées',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final visit in visits)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(formatVisitSlot(visit.startsAt)),
                  subtitle: Text(
                    visit.location.isEmpty
                        ? 'En attente de sa réponse'
                        : '${visit.location}, en attente de sa réponse',
                  ),
                  trailing: OutlinedButton(
                    onPressed: _busy ? null : () => _withdraw(visit),
                    // Plusieurs visites, plusieurs boutons : le lecteur d'écran dit
                    // laquelle chacun retire.
                    child: Semantics(
                      label: 'Retirer la visite du ${formatVisitSlot(visit.startsAt)}',
                      excludeSemantics: true,
                      child: const Text('Retirer'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
      err: (error) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(liveRegion: true, child: Text(error.message)),
            ),
            TextButton(onPressed: _load, child: const Text('Réessayer')),
          ],
        ),
      ),
    );
  }
}
