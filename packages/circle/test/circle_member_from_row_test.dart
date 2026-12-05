import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';

void main() {
  test('lit le rôle et le nom du profil joint', () {
    final m = circleMemberFromRow({
      'id': 'm1',
      'profile_id': 'p1',
      'role': 'principal',
      'profiles': {'full_name': ' Yann '},
    });

    expect(m.role, CircleMemberRole.principal);
    expect(m.fullName, 'Yann');
    expect(m.profileId, 'p1');
  });

  test('lit le pseudo du profil joint quand le nom complet manque', () {
    final m = circleMemberFromRow({
      'id': 'm1',
      'profile_id': 'p1',
      'role': 'membre',
      'profiles': {'full_name': null, 'display_name': 'Bob'},
    });

    expect(m.fullName, isNull);
    expect(m.displayName, 'Bob');
    expect(m.name, 'Bob');
  });

  // Ce que PostgREST renvoie quand la RLS de `profiles` cache le profil, ou quand le nom est vide.
  for (final profile in [
    null,
    <String, dynamic>{'full_name': null, 'display_name': null},
    <String, dynamic>{'full_name': '  ', 'display_name': ' '},
  ]) {
    test('garde le membre sans nom quand le profil joint vaut $profile', () {
      final m = circleMemberFromRow({'id': 'm2', 'profile_id': 'p2', 'role': 'membre', 'profiles': profile});

      expect(m.role, CircleMemberRole.membre);
      expect(m.name, isNull);
    });
  }

  test('refuse un rôle inconnu', () {
    expect(
      () => circleMemberFromRow({'id': 'm3', 'profile_id': 'p3', 'role': 'invite', 'profiles': null}),
      throwsFormatException,
    );
  });
}
