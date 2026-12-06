import 'package:flutter/material.dart';

import '../domain/entities/activity.dart';
import 'activity_labels.dart';
import 'activity_photos_page.dart';

/// Carte d'une activité, sur le modèle de la maquette `aidant-activites.html` : la
/// première photo si la structure en a publié, le titre, puis une ligne par information
/// (date, lieu, places ou photos) et l'action en pleine largeur.
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.activity,
    required this.now,
    required this.photoBuilder,
    this.past = false,
    this.action,
    this.onTap,
  });

  final Activity activity;
  final DateTime now;
  final PhotoBuilder photoBuilder;

  /// Activité passée : on compte ses photos au lieu de ses places.
  final bool past;

  /// Bouton ou mention en bas de carte, étiré sur toute la largeur.
  final Widget? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = activity;
    final ongoing = !past && a.isOngoingAt(now);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (a.photos.isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: photoBuilder(
                  a.photos.first,
                  semanticLabel: photoLabel(a.title, 0, a.photos.length),
                  fit: BoxFit.cover,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    a.title,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  if (ongoing) ...[const SizedBox(height: 8), const _OngoingBadge()],
                  const SizedBox(height: 12),
                  _Info(icon: Icons.calendar_today_outlined, text: cardDateLabel(a.startsAt, now)),
                  _Info(icon: Icons.place_outlined, text: a.location),
                  past
                      ? _Info(
                          icon: Icons.photo_library_outlined,
                          text: _sentence(photoCountLabel(a.photos.length)),
                        )
                      : _Info(
                          icon: Icons.groups_outlined,
                          text: _sentence(capacityLabel(a.capacity)),
                        ),
                  if (action case final action?) ...[const SizedBox(height: 4), action],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une ligne de carte commence par une majuscule : « places non communiquées » se lit
/// ailleurs au milieu d'une phrase.
String _sentence(String label) =>
    label.isEmpty ? label : label[0].toUpperCase() + label.substring(1);

/// Une ligne d'information : icône puis texte, comme `.s-info` dans la maquette.
class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// « En cours » en pastille, la forme et le mot ne reposent pas sur la seule couleur.
class _OngoingBadge extends StatelessWidget {
  const _OngoingBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          border: Border.all(color: scheme.onSecondaryContainer, width: 2),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          'En cours',
          style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
