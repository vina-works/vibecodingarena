import 'package:test/test.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  test('seul admin peut changer les rôles', () {
    for (final role in AppRole.values) {
      expect(can(role, Permission.changeRoles), role == AppRole.admin);
    }
  });

  test('admin et moderator lisent tous les profils, pas user ni client', () {
    expect(can(AppRole.admin, Permission.viewAllProfiles), isTrue);
    expect(can(AppRole.moderator, Permission.viewAllProfiles), isTrue);
    expect(can(AppRole.user, Permission.viewAllProfiles), isFalse);
    expect(can(AppRole.client, Permission.viewAllProfiles), isFalse);
  });

  test('un rôle inconnu retombe sur user', () {
    expect(AppRole.fromName('root'), AppRole.user);
    expect(AppRole.fromName(null), AppRole.user);
  });
}
