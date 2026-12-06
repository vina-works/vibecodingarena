import 'package:url_launcher/url_launcher.dart';

import '../domain/url_opener.dart';

/// Ouvre l'adresse dans le navigateur de l'appareil, jamais dans l'app : sur mobile,
/// `externalApplication` sort de l'app. Sur le web, l'ouverture dépend du navigateur : l'appel
/// vient après un échange réseau, hors du geste de l'utilisateur, et Safari peut bloquer
/// l'onglet. L'app web (autre ticket) devra le vérifier.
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
