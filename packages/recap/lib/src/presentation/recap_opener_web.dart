import 'package:web/web.dart' as web;

/// Ouvre le PDF signé dans un nouvel onglet du navigateur Web.
///
/// Pas d'option `noopener` : avec elle, `window.open` renvoie toujours `null`
/// et on ne saurait plus si le navigateur a bloqué l'onglet. On coupe le lien
/// vers notre page à la main, juste après l'ouverture.
Future<bool> openRecapUrl(String url) async {
  final opened = web.window.open(url, '_blank');
  if (opened == null) return false;
  opened.opener = null;
  return true;
}
