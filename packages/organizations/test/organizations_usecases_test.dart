import 'package:flutter_test/flutter_test.dart';
import 'package:vca_organizations/src/domain/entities/organization.dart';
import 'package:vca_organizations/src/domain/repositories/organization_repository.dart';
import 'package:vca_organizations/src/domain/usecases/get_my_organization.dart';
import 'package:vca_organizations/src/domain/usecases/save_my_organization.dart';
import 'package:vca_shared/vca_shared.dart';

class FakeOrganizationRepository implements OrganizationRepository {
  int getCalls = 0;
  int saveCalls = 0;
  Organization? stored;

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
}
