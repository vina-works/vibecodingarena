import 'package:url_launcher/url_launcher.dart';

import '../domain/url_opener.dart';

/// Ouvre l'adresse dans le navigateur de l'appareil, jamais dans l'app : sur mobile,
/// `externalApplication` sort de l'app ; sur le web, l'adresse s'ouvre dans un nouvel onglet.
class UrlLauncherOpener implements UrlOpener {
  const UrlLauncherOpener();

  @override
  Future<bool> open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
