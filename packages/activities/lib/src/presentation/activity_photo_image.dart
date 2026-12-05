import 'package:flutter/material.dart';

import 'activity_photo_image_stub.dart'
    if (dart.library.js_interop) 'activity_photo_image_web.dart';

/// Widget d'affichage d'une photo d'activité compatible Web (sans blocage CORS) et mobile.
class ActivityPhotoImage extends StatelessWidget {
  const ActivityPhotoImage({
    super.key,
    required this.url,
    required this.height,
    this.width,
  });

  final String url;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: buildPlatformActivityPhoto(
        url: url,
        height: height,
        width: width,
      ),
    );
  }
}
