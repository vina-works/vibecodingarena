import 'package:url_launcher/url_launcher.dart';

/// Lance une adresse dans l'application du téléphone qui sait l'afficher.
typedef LaunchUri = Future<bool> Function(Uri uri);

Future<bool> _launchExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Ouvre le PDF du Carnet du mois. Rend `false` si l'adresse n'est pas une
/// adresse web ou si le téléphone n'a rien pour l'afficher.
///
/// Le PDF s'ouvre hors de l'app : le navigateur ou la visionneuse du
/// téléphone sait le lire, le zoomer et le partager, ce que l'app n'a pas à
/// refaire. Seules les adresses http et https passent : l'adresse vient du
/// réseau, elle ne doit jamais lancer un appel ou lire un fichier local.
Future<bool> openRecapUrl(String url, {LaunchUri? launch}) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  try {
    return await (launch ?? _launchExternally)(uri);
  } catch (_) {
    return false;
  }
}
