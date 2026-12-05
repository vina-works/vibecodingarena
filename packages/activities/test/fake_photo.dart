import 'package:flutter/widgets.dart';

/// Remplace Image.network : un carré qui garde l'adresse en clé et le texte
/// alternatif, sans toucher le réseau.
Widget fakePhoto(String url, {required String semanticLabel, required BoxFit fit}) => Semantics(
      label: semanticLabel,
      image: true,
      child: SizedBox(key: ValueKey(url), width: 40, height: 40, child: const ColoredBox(color: Color(0xFF888888))),
    );
