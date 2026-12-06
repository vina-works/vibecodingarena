/// Configuration de la suite e2e, passée par `--dart-define-from-file=../../config/e2e.json`.
///
/// Chaque clé est lue à la demande : un fichier de test n'exige que les clés qu'il utilise.
/// Les noms sont écrits en toutes lettres parce que `String.fromEnvironment` doit être
/// constant pour fonctionner sur le web.
abstract final class E2eConfig {
  static String get supabaseUrl =>
      _require('SUPABASE_URL', const String.fromEnvironment('SUPABASE_URL'));
  static String get supabasePublishableKey => _require(
      'SUPABASE_PUBLISHABLE_KEY', const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'));

  /// Compte A, aidant principal des proches de test.
  static E2eAccount get principal => E2eAccount(
        email: _require('E2E_PRINCIPAL_EMAIL', const String.fromEnvironment('E2E_PRINCIPAL_EMAIL')),
        password: _require(
            'E2E_PRINCIPAL_PASSWORD', const String.fromEnvironment('E2E_PRINCIPAL_PASSWORD')),
        name: _require('E2E_PRINCIPAL_NAME', const String.fromEnvironment('E2E_PRINCIPAL_NAME')),
      );

  /// Compte B, simple membre.
  static E2eAccount get member => E2eAccount(
        email: _require('E2E_MEMBER_EMAIL', const String.fromEnvironment('E2E_MEMBER_EMAIL')),
        password:
            _require('E2E_MEMBER_PASSWORD', const String.fromEnvironment('E2E_MEMBER_PASSWORD')),
        name: _require('E2E_MEMBER_NAME', const String.fromEnvironment('E2E_MEMBER_NAME')),
      );

  /// Proche P, avec une ville et des centres d'intérêt.
  static String get careRecipient =>
      _require('E2E_CARE_RECIPIENT', const String.fromEnvironment('E2E_CARE_RECIPIENT'));

  /// Proche V, sans rien.
  static String get emptyCareRecipient => _require(
      'E2E_EMPTY_CARE_RECIPIENT', const String.fromEnvironment('E2E_EMPTY_CARE_RECIPIENT'));

  static String get upcomingActivity =>
      _require('E2E_UPCOMING_ACTIVITY', const String.fromEnvironment('E2E_UPCOMING_ACTIVITY'));
  static String get upcomingTheme =>
      _require('E2E_UPCOMING_THEME', const String.fromEnvironment('E2E_UPCOMING_THEME'));
  static String get pastActivity =>
      _require('E2E_PAST_ACTIVITY', const String.fromEnvironment('E2E_PAST_ACTIVITY'));
  static String get pastActivityNoPhoto => _require(
      'E2E_PAST_ACTIVITY_NO_PHOTO', const String.fromEnvironment('E2E_PAST_ACTIVITY_NO_PHOTO'));

  static String get journalContent =>
      _require('E2E_JOURNAL_CONTENT', const String.fromEnvironment('E2E_JOURNAL_CONTENT'));
  static String get journalMood =>
      _require('E2E_JOURNAL_MOOD', const String.fromEnvironment('E2E_JOURNAL_MOOD'));
  static String get journalMeal =>
      _require('E2E_JOURNAL_MEAL', const String.fromEnvironment('E2E_JOURNAL_MEAL'));
}

/// Un compte de test sur la pile distante.
class E2eAccount {
  const E2eAccount({required this.email, required this.password, required this.name});

  final String email;
  final String password;

  /// Pseudo affiché dans l'app.
  final String name;
}

String _require(String key, String value) {
  if (value.trim().isEmpty) {
    throw StateError(
      'La clé $key manque dans la configuration e2e. Ajoute-la à config/e2e.json '
      '(modèle : config/e2e.example.json) et lance avec '
      '--dart-define-from-file=../../config/e2e.json.',
    );
  }
  return value;
}
