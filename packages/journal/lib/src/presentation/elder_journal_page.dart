import 'package:flutter/material.dart';
import 'package:vca_shared/vca_shared.dart';

import '../domain/entities/elder_journal.dart';
import '../domain/entities/journal_entry.dart';
import '../domain/usecases/load_elder_journal.dart';
import 'journal_dates.dart';

/// Écran des nouvelles de l'établissement pour la personne aidée (lecture seule).
/// Affiche une seule nouvelle à la fois, avec navigation accessible et grand texte.
class ElderJournalPage extends StatefulWidget {
  const ElderJournalPage({
    super.key,
    required this.careRecipientId,
    required this.loadElderJournal,
  });

  final String careRecipientId;
  final LoadElderJournal loadElderJournal;

  @override
  State<ElderJournalPage> createState() => _ElderJournalPageState();
}

class _ElderJournalPageState extends State<ElderJournalPage> {
  Result<ElderJournal>? _result;
  int _request = 0;
  late final PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _fetch();
  }

  @override
  void didUpdateWidget(ElderJournalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.careRecipientId != widget.careRecipientId) {
      _currentPage = 0;
      if (_pageController.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients) {
            _pageController.jumpToPage(0);
          }
        });
      }
      _result = null;
      _fetch();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_result != null) setState(() => _result = null);
    final request = ++_request;
    final result = await widget.loadElderJournal(
      careRecipientId: widget.careRecipientId,
    );
    if (!mounted || request != _request) return;
    setState(() {
      _result = result;
      _currentPage = 0;
    });
  }

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;

    return Scaffold(
      appBar: AppBar(title: const Text('Les nouvelles')),
      body: SafeArea(
        child: result == null
            ? const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Chargement des nouvelles',
                ),
              )
            : result.when(
                ok: (journal) => journal.entries.isEmpty
                    ? _emptyState(theme, journal)
                    : _content(theme, journal),
                err: (error) => _errorState(theme, error.message),
              ),
      ),
    );
  }

  Widget _emptyState(ThemeData theme, ElderJournal journal) {
    final message = journal.organizationName == null
        ? "Aucun établissement n'est relié à votre fiche."
        : "Votre établissement n'a pas encore publié de nouvelle.";

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (journal.organizationName case final orgName?) ...[
              Semantics(
                header: true,
                child: Text(
                  orgName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _fetch,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualiser'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorState(ThemeData theme, String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _fetch,
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    ),
  );

  Widget _content(ThemeData theme, ElderJournal journal) {
    final entries = journal.entries;
    final total = entries.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (journal.organizationName case final orgName?)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Semantics(
              header: true,
              child: Text(
                orgName,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: total,
            onPageChanged: (page) => setState(() => _currentPage = page),
            itemBuilder: (context, index) => _entryView(
              theme,
              entries[index],
              isActive: index == _currentPage,
            ),
          ),
        ),
        _navigationBar(theme, total),
      ],
    );
  }

  Widget _entryView(
    ThemeData theme,
    JournalEntry entry, {
    required bool isActive,
  }) {
    final day = dayMonthYearLabel(entry.entryDate);
    final title = entry.isVisit ? 'Visite du $day' : 'Nouvelle du $day';
    // Une visite n'est pas publiée : pas de « Publiée le ».
    final publishedDate = entry.isVisit
        ? null
        : publicationDateLabel(entry.createdAt);

    return Semantics(
      liveRegion: isActive,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (publishedDate != null) ...[
              const SizedBox(height: 8),
              Text(
                publishedDate,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text(
              entry.content,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navigationBar(ThemeData theme, int total) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: theme.colorScheme.surface,
      border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_currentPage + 1} sur $total',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        // Deux boutons pleine largeur : à 320 px et avec le texte agrandi,
        // une seule rangée ne tient pas et déborderait.
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _currentPage > 0
                ? () => _goToPage(_currentPage - 1)
                : null,
            icon: const Icon(Icons.chevron_left),
            label: const Text('Précédente'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _currentPage < total - 1
                ? () => _goToPage(_currentPage + 1)
                : null,
            icon: const Icon(Icons.chevron_right),
            label: const Text('Suivante'),
          ),
        ),
      ],
    ),
  );
}
