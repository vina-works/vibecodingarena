import 'package:flutter_test/flutter_test.dart';
import 'package:vca_organizations/src/domain/entities/organization.dart';
import 'package:vca_organizations/src/domain/entities/organization_member.dart';
import 'package:vca_organizations/src/domain/repositories/organization_repository.dart';
import 'package:vca_organizations/src/domain/usecases/add_organization_staff.dart';
import 'package:vca_organizations/src/domain/usecases/get_my_organization.dart';
import 'package:vca_organizations/src/domain/usecases/list_organization_staff.dart';
import 'package:vca_organizations/src/domain/usecases/remove_organization_staff.dart';
import 'package:vca_organizations/src/domain/usecases/save_my_organization.dart';
import 'package:vca_shared/vca_shared.dart';

class FakeOrganizationRepository implements OrganizationRepository {
  int getCalls = 0;
  int saveCalls = 0;
  int addStaffCalls = 0;
  int removeStaffCalls = 0;
  Organization? stored;
  final List<OrganizationMember> staff = [];

  @override
  Future<Result<Organization?>> getMyOrganization() async {
    getCalls++;
    return Result.ok(stored);
  }

  @override
  Future<Result<Organization>> saveMyOrganization({
    required String name,
    required OrganizationType type,
    required String address,
  }) async {
    saveCalls++;
    stored = Organization(
      id: 'org-1',
      name: name,
      type: type,
      address: address,
      createdAt: DateTime.utc(2026, 12, 5),
    );
    return Result.ok(stored!);
  }

  @override
  Future<Result<List<OrganizationMember>>> listOrganizationStaff() async =>
      Result.ok(List.of(staff));

  @override
  Future<Result<OrganizationMember>> addOrganizationStaff({
    required String email,
  }) async {
    addStaffCalls++;
    final member = OrganizationMember(
      profileId: 'u-${staff.length + 1}',
      displayName: 'Collègue',
      email: email,
      createdAt: DateTime.utc(2026, 12, 5),
    );
    staff.add(member);
    return Result.ok(member);
  }

  @override
  Future<Result<void>> removeOrganizationStaff({
    required String profileId,
  }) async {
    removeStaffCalls++;
    staff.removeWhere((m) => m.profileId == profileId);
    return const Result.ok(null);
  }
}

AppErrorCode? _code<T>(Result<T> r) =>
    r.when(ok: (_) => null, err: (e) => e.code);

void main() {
  group('getMyOrganization', () {
    test('délègue au repository', () async {
      final repo = FakeOrganizationRepository();
      final res = await makeGetMyOrganization(repository: repo)();
      expect(res.isOk, isTrue);
      expect(repo.getCalls, 1);
    });
  });

  group('saveMyOrganization', () {
    test('refuse un nom trop court sans appeler le repository', () async {
      final repo = FakeOrganizationRepository();
      final res = await makeSaveMyOrganization(repository: repo)(
        name: 'A',
        type: OrganizationType.association,
        address: '12 rue Nationale, Lille',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.saveCalls, 0);
    });

    test('refuse un nom de plus de 120 caractères', () async {
      final repo = FakeOrganizationRepository();
      final res = await makeSaveMyOrganization(repository: repo)(
        name: 'x' * 121,
        type: OrganizationType.association,
        address: '12 rue Nationale, Lille',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.saveCalls, 0);
    });

    test('refuse une adresse vide ou trop courte', () async {
      final repo = FakeOrganizationRepository();
      final res = await makeSaveMyOrganization(repository: repo)(
        name: 'Club des Lilas',
        type: OrganizationType.ccas,
        address: ' ',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.saveCalls, 0);
    });

    test('refuse une adresse de plus de 200 caractères', () async {
      final repo = FakeOrganizationRepository();
      final res = await makeSaveMyOrganization(repository: repo)(
        name: 'Club des Lilas',
        type: OrganizationType.mairie,
        address: 'x' * 201,
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.saveCalls, 0);
    });

    test('nettoie les espaces et délègue quand les entrées sont valides',
        () async {
      final repo = FakeOrganizationRepository();
      final res = await makeSaveMyOrganization(repository: repo)(
        name: '  Club des Lilas  ',
        type: OrganizationType.association,
        address: '  12 rue Nationale, Lille  ',
      );
      expect(res.isOk, isTrue);
      expect(repo.saveCalls, 1);
      expect(repo.stored?.name, 'Club des Lilas');
      expect(repo.stored?.address, '12 rue Nationale, Lille');
      expect(repo.stored?.type, OrganizationType.association);
    });
  });

  group('organizationStaff', () {
    test('addOrganizationStaff refuse un e-mail invalide sans appeler le repository',
        () async {
      final repo = FakeOrganizationRepository();
      final res = await makeAddOrganizationStaff(repository: repo)(
        email: 'pas-un-email',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.addStaffCalls, 0);
    });

    test('nettoie l\'e-mail et liste le collègue ajouté', () async {
      final repo = FakeOrganizationRepository();
      final addRes = await makeAddOrganizationStaff(repository: repo)(
        email: '  Carol@Mairie.FR ',
      );
      expect(addRes.isOk, isTrue);
      expect(repo.addStaffCalls, 1);

      final listRes = await makeListOrganizationStaff(repository: repo)();
      final members =
          listRes.when(ok: (m) => m, err: (_) => throw StateError(''));
      expect(members.single.email, 'carol@mairie.fr');
    });

    test('removeOrganizationStaff refuse un identifiant vide sans appeler le repository',
        () async {
      final repo = FakeOrganizationRepository();
      final res = await makeRemoveOrganizationStaff(repository: repo)(
        profileId: '   ',
      );
      expect(_code(res), AppErrorCode.validation);
      expect(repo.removeStaffCalls, 0);
    });

    test('removeOrganizationStaff nettoie l\'identifiant et retire le membre',
        () async {
      final repo = FakeOrganizationRepository();
      final addRes = await makeAddOrganizationStaff(repository: repo)(
        email: 'carol@mairie.fr',
      );
      final added = addRes.when(ok: (m) => m, err: (_) => throw StateError(''));

      final removeRes = await makeRemoveOrganizationStaff(repository: repo)(
        profileId: '  ${added.profileId}  ',
      );
      expect(removeRes.isOk, isTrue);
      expect(repo.removeStaffCalls, 1);
      expect(repo.staff, isEmpty);
    });
  });
}
