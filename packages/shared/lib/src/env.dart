/// Configuration injectée au build, jamais écrite dans le dépôt :
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
/// Seule la clé publishable (publique) a sa place ici. Jamais la clé secrète.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Adresse publique de l'app, utilisée dans les liens des e-mails.
  /// Facultatif sur le web (on prend l'adresse de la page).
  static const siteUrl = String.fromEnvironment('SITE_URL');

  /// Adresse et clé de la passerelle OCR (facultatives).
  static const ocrApiUrl = String.fromEnvironment('OCR_API_URL');
  static const ocrApiKey = String.fromEnvironment('OCR_API_KEY');

  /// Adresse et clé du serveur STT en streaming (facultatives, la clé ne se commite pas).
  static const sttApiUrl = String.fromEnvironment('STT_API_URL');
  static const sttApiKey = String.fromEnvironment('STT_API_KEY');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static bool get isOcrConfigured =>
      ocrApiUrl.isNotEmpty && ocrApiKey.isNotEmpty;

  static bool get isSttConfigured =>
      sttApiUrl.isNotEmpty && sttApiKey.isNotEmpty;
}
