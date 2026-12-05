import 'package:flutter/material.dart';

import '../domain/entities/activity.dart';
import 'activity_labels.dart';

/// Dessine une photo à partir de son adresse. Les tests en passent un autre
/// pour ne jamais toucher le réseau.
typedef PhotoBuilder = Widget Function(String url, {required String semanticLabel, required BoxFit fit});

/// Photo chargée depuis son adresse. Si elle ne s'affiche pas, une icône et une
/// phrase le disent, jamais une trace.
Widget networkPhoto(String url, {required String semanticLabel, required BoxFit fit}) => Image.network(
      url,
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder: (_, _, _) => const Center(
        child: Icon(Icons.broken_image_outlined, semanticLabel: "La photo n'a pas pu s'afficher."),
      ),
    );

/// Galerie des photos publiées après une activité passée.
class ActivityPhotosPage extends StatelessWidget {
  const ActivityPhotosPage({super.key, required this.activity, this.photoBuilder = networkPhoto});

  final Activity activity;
  final PhotoBuilder photoBuilder;

  @override
  Widget build(BuildContext context) {
    final photos = activity.photos;
    return Scaffold(
      appBar: AppBar(title: Text(activity.title)),
      body: photos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  "Aucune photo n'a été publiée pour cette activité.",
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 160,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: photos.length,
              itemBuilder: (context, i) {
                final label = photoLabel(activity.title, i, photos.length);
                return InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PhotoViewerPage(
                      url: photos[i],
                      label: label,
                      photoBuilder: photoBuilder,
                    ),
                  )),
                  child: Semantics(
                    button: true,
                    hint: 'Ouvrir en grand',
                    child: photoBuilder(photos[i], semanticLabel: label, fit: BoxFit.cover),
                  ),
                );
              },
            ),
    );
  }
}

/// Une photo en plein écran, qu'on peut agrandir avec deux doigts.
class PhotoViewerPage extends StatelessWidget {
  const PhotoViewerPage({super.key, required this.url, required this.label, this.photoBuilder = networkPhoto});

  final String url;
  final String label;
  final PhotoBuilder photoBuilder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(label),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(child: photoBuilder(url, semanticLabel: label, fit: BoxFit.contain)),
      ),
    );
  }
}
