import 'package:url_launcher/url_launcher.dart';

/// Signature d'une fonction qui lance une URI dans une application externe.
typedef LaunchUri = Future<bool> Function(Uri uri);

Future<bool> _launchExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Ouvre l'adresse d'un Carnet du mois dans le navigateur ou la visionneuse externe.
///
/// Retourne false si l'adresse est invalide, si son schéma n'est pas http ou https
/// avec une autorité, ou si l'ouverture échoue. L'adresse venant du réseau, restreindre
/// le schéma te protège contre le lancement d'un appel téléphonique ou la lecture d'un fichier local.
Future<bool> openRecapInBrowser(String url, {LaunchUri? launch}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  try {
    return await (launch ?? _launchExternally)(uri);
  } catch (_) {
    return false;
  }
}
