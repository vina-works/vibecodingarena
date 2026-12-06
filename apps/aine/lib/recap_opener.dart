import 'package:url_launcher/url_launcher.dart';

/// Ouvre le PDF signé hors de l'application, avec le lecteur du téléphone.
/// Le package `vca_recap` ne peut pas le faire seul : son opener par défaut est
/// un stub qui répond toujours `false` sur mobile.
Future<bool> openRecapInBrowser(String url) async {
  try {
    return await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}
