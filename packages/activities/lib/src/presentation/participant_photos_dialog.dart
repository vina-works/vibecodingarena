import 'package:flutter/material.dart';

import 'activity_photo_image.dart';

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
                  return ActivityPhotoImage(
                    url: url,
                    height: 200,
                    width: double.infinity,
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
