import 'dart:convert';

import 'package:flutter/material.dart';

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

  return Image.network(
    url,
    width: width,
    height: height,
    fit: BoxFit.cover,
    errorBuilder: (context, _, _) => Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.broken_image_outlined),
    ),
  );
}
