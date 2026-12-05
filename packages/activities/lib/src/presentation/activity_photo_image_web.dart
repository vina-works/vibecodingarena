import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Affiche une image sur Flutter Web via un élément HTML <img> natif
/// pour éviter les blocages CORS de CanvasKit sur les URLs externes.
Widget buildPlatformActivityPhoto({
  required String url,
  required double height,
  double? width,
}) {
  if (url.startsWith('data:image/')) {
    final comma = url.indexOf(',');
    if (comma > 0) {
      try {
        final bytes = base64Decode(url.substring(comma + 1));
        return Image.memory(
          bytes,
          width: width,
          height: height,
          fit: BoxFit.cover,
        );
      } catch (_) {}
    }
  }

  return SizedBox(
    width: width ?? double.infinity,
    height: height,
    child: HtmlElementView.fromTagName(
      tagName: 'img',
      onElementCreated: (Object element) {
        final img = element as web.HTMLImageElement;
        img.src = url;
        img.alt = "Photo de l'activité";
        img.style.width = '100%';
        img.style.height = '100%';
        img.style.objectFit = 'cover';
        img.style.borderRadius = '8px';
      },
    ),
  );
}
