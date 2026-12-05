import 'app_role.dart';

/// Permissions explicites, sans hiérarchie entre rôles.
enum Permission {
  viewOwnProfile,
  editOwnProfile,
  viewAllProfiles,
  changeRoles,
}

const Map<AppRole, Set<Permission>> permissionsByRole = {
  AppRole.user: {Permission.viewOwnProfile, Permission.editOwnProfile},
  AppRole.client: {Permission.viewOwnProfile, Permission.editOwnProfile},
  AppRole.moderator: {
    Permission.viewOwnProfile,
    Permission.editOwnProfile,
    Permission.viewAllProfiles,
  },
  AppRole.admin: {
    Permission.viewOwnProfile,
    Permission.editOwnProfile,
    Permission.viewAllProfiles,
    Permission.changeRoles,
  },
};

bool can(AppRole role, Permission permission) =>
    permissionsByRole[role]?.contains(permission) ?? false;
