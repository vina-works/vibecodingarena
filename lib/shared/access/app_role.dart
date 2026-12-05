/// Rôles de l'application. Miroir de l'enum SQL `public.app_role`.
/// Pour ajouter un rôle : nouvelle migration (enum SQL) + ici + [permissionsByRole].
enum AppRole {
  user,
  client,
  moderator,
  admin;

  static AppRole fromName(String? name) =>
      AppRole.values.firstWhere((r) => r.name == name, orElse: () => AppRole.user);
}
