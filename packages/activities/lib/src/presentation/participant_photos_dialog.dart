import 'package:flutter/material.dart';

/// Galerie des photos publiées par la structure pour les participants.
class ParticipantPhotosDialog extends StatelessWidget {
  const ParticipantPhotosDialog({
    super.key,
    required this.activityTitle,
    required this.photos,
  });

  final String activityTitle;
  final List<String> photos;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Photos : $activityTitle'),
      content: SizedBox(
        width: 520,
        height: 360,
        child: photos.isEmpty
            ? const Center(
                child: Text(
                  "Aucune photo publiée pour le moment par l'association.",
                  textAlign: TextAlign.center,
                ),
              )
            : ListView.separated(
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final url = photos[index];
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      url,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 80,
                        alignment: Alignment.center,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: Text(url, maxLines: 2),
                      ),
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
