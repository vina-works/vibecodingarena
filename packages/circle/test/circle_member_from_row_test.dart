import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/data/repositories/supabase_care_recipient_repository.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';

CircleMember _row(String role, Map<String, dynamic>? profile, {String? joinedAt = '2026-12-01T10:00:00+00:00'}) =>
    circleMemberFromRow({'id': 'm1', 'profile_id': 'p1', 'role': role, 'joined_at': joinedAt, 'profiles': profile});

void main() {
  test('lit le rôle, le nom et le pseudo du profil joint', () {
    final m = _row('principal', {'full_name': ' Yann ', 'display_name': 'yannou'});
    expect(
      (m.role, m.profileId, m.fullName, m.displayName, m.name),
      (CircleMemberRole.principal, 'p1', 'Yann', 'yannou', 'yannou'),
    );

    // Le pseudo sert de nom, rempli ou non le nom complet.
    expect(_row('membre', {'full_name': null, 'display_name': 'Bob'}).name, 'Bob');
  });

  // Ce que PostgREST renvoie quand la RLS de `profiles` cache le profil, ou quand le nom est vide.
  for (final profile in [
    null,
    <String, dynamic>{'full_name': null},
    <String, dynamic>{'full_name': ' ', 'display_name': ' '},
  ]) {
    test('garde le membre sans nom quand le profil joint vaut $profile', () {
      final m = _row('membre', profile);
      expect((m.role, m.name), (CircleMemberRole.membre, null));
    });
  }

  test("lit la date d'entrée ; sans elle, la ligne est en attente", () {
    final joined = _row('membre', null);
    expect((joined.joinedAt, joined.isPending), (DateTime.utc(2026, 12, 1, 10), false));
    final pending = _row('membre', null, joinedAt: null);
    expect((pending.joinedAt, pending.isPending), (null, true));
  });

  test('refuse un rôle inconnu', () {
    expect(() => _row('invite', null), throwsFormatException);
  });

  test('lit phone_shared_with_elder ; sans la clé, vaut false par défaut', () {
    final shared = circleMemberFromRow({
      'id': 'm1',
      'profile_id': 'p1',
      'role': 'principal',
      'joined_at': '2026-12-01T10:00:00+00:00',
      'profiles': null,
      'phone_shared_with_elder': true,
    });
    expect(shared.phoneSharedWithElder, isTrue);

    final notShared = _row('principal', null);
    expect(notShared.phoneSharedWithElder, isFalse);
  });
}
