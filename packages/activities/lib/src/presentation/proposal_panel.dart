import 'package:flutter/material.dart';

import '../domain/entities/activity_proposal.dart';
import '../domain/entities/registration_record.dart';
import '../domain/usecases/answer_proposal.dart';
import '../domain/usecases/load_proposal.dart';
import 'date_format.dart';

/// Panneau présentant la proposition d'activité en cours à la personne aidée (AIN-04, #34).
class ProposalPanel extends StatefulWidget {
  const ProposalPanel({
    super.key,
    required this.careRecipientId,
    required this.loadProposal,
    required this.answerProposal,
    this.onAnswered,
  });

  final String careRecipientId;
  final LoadProposal loadProposal;
  final AnswerProposal answerProposal;

  /// Appelé une fois, quand la réponse est enregistrée : l'accueil s'en sert pour
  /// relire ce qui dépend de la réponse, comme les prochaines visites.
  final ValueChanged<ActivityProposal>? onAnswered;

  @override
  State<ProposalPanel> createState() => _ProposalPanelState();
}

class _ProposalPanelState extends State<ProposalPanel> {
  bool _loading = true;
  String? _loadError;
  ActivityProposal? _proposal;
  String? _answerError;
  ActivityProposal? _answered;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final res = await widget.loadProposal(
      careRecipientId: widget.careRecipientId,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      res.when(
        ok: (proposal) => _proposal = proposal,
        err: (error) => _loadError = error.message,
      );
    });
  }

  Future<void> _answer(bool accepted) async {
    if (_busy || _proposal == null || _answered != null) return;
    setState(() {
      _busy = true;
      _answerError = null;
    });
    final res = await widget.answerProposal(
      registrationId: _proposal!.registrationId,
      accepted: accepted,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      res.when(
        ok: (answered) => _answered = answered,
        err: (error) => _answerError = error.message,
      );
    });
    if (_answered case final answered?) widget.onAnswered?.call(answered);
  }

  /// Hauteur du panneau quand il porte une proposition (ou sa réponse) : Oui et
  /// Non gardent leur taille sur tous les écrans. Sans proposition, le panneau
  /// ne prend que la hauteur de sa phrase, pour laisser la place à l'accueil.
  static const _proposalHeight = 340.0;

  @override
  Widget build(BuildContext context) {
    final hasProposal =
        !_loading &&
        _loadError == null &&
        (_answered != null || _proposal != null);
    final body = _body(context);
    return hasProposal ? SizedBox(height: _proposalHeight, child: body) : body;
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Semantics(
            label: 'Chargement de la proposition',
            child: const CircularProgressIndicator(),
          ),
        ),
      );
    }

    if (_loadError != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _load, child: const Text('Réessayer')),
        ],
      );
    }

    if (_answered != null) {
      final title = _answered!.activityTitle;
      // « Vous participerez à Visite de Marie » ne se dit pas : une visite se
      // reçoit, et son titre porte déjà « Visite de ».
      final visit = _answered!.isVisit
          ? 'la ${title.isEmpty ? 'visite' : '${title[0].toLowerCase()}${title.substring(1)}'}'
          : null;
      final message = switch (_answered!.status) {
        RegistrationStatus.acceptee when visit != null =>
          "C'est noté. Vous recevrez $visit.",
        RegistrationStatus.refusee when visit != null =>
          "C'est noté. Vous ne recevrez pas $visit.",
        RegistrationStatus.acceptee =>
          "C'est noté. Vous participerez à $title.",
        RegistrationStatus.refusee =>
          "C'est noté. Vous ne participerez pas à $title.",
        _ => "Votre réponse n'a pas été enregistrée. Réessayez.",
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              // Le bouton d'appel et la déconnexion prennent de la place en
              // bas : sur un petit écran, le message reste lisible et ne se
              // fait jamais couper.
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Votre famille verra votre réponse.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_proposal == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Aucune activité proposée pour le moment.',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
      );
    }

    final proposal = _proposal!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          flex: 3,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'On vous propose',
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    header: true,
                    child: Text(
                      proposal.activityTitle,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    formatActivitySlot(proposal.startsAt, proposal.endsAt),
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (proposal.location.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'À ${proposal.location}',
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (_answerError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _answerError!,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                'On enregistre votre réponse.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        Expanded(
          flex: 2,
          child: FilledButton(
            style: FilledButton.styleFrom(
              textStyle: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
              minimumSize: const Size.fromHeight(96),
            ),
            onPressed: _busy ? null : () => _answer(true),
            child: const Text('Oui'),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          flex: 2,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              textStyle: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
              minimumSize: const Size.fromHeight(96),
            ),
            onPressed: _busy ? null : () => _answer(false),
            child: const Text('Non'),
          ),
        ),
      ],
    );
  }
}
