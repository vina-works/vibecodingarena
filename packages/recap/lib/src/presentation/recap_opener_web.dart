import 'package:web/web.dart' as web;

/// Ouvre le PDF signé dans un nouvel onglet du navigateur Web.
Future<bool> openRecapUrl(String url) async {
  final opened = web.window.open(url, '_blank', 'noopener,noreferrer');
  return opened != null;
}
