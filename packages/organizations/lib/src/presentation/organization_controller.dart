import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/organization.dart';
import '../domain/entities/organization_member.dart';

class OrganizationController extends ChangeNotifier {
  OrganizationController(this._useCases);

  final OrganizationsUseCases _useCases;

  Organization? organization;
  List<OrganizationMember> staff = const [];
  bool loading = false;
  bool loadingStaff = false;
  bool busy = false;
  String? error;
  String? info;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    final res = await _useCases.getMyOrganization();
    await res.when(
      ok: (org) async {
        organization = org;
        if (org != null) {
          await _fetchStaff();
        } else {
          staff = const [];
        }
      },
      err: (e) async => error = e.message,
    );
    loading = false;
    notifyListeners();
  }

  Future<void> loadStaff() async {
    loadingStaff = true;
    error = null;
    notifyListeners();
    await _fetchStaff();
    loadingStaff = false;
    notifyListeners();
  }

  Future<void> _fetchStaff() async {
    final res = await _useCases.listOrganizationStaff();
    res.when(
      ok: (members) => staff = members,
      err: (e) => error ??= e.message,
    );
  }

  Future<bool> addStaffMember(String email) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    final res = await _useCases.addOrganizationStaff(email: email);
    final ok = res.when(
      ok: (member) {
        staff = [...staff, member];
        info = '${member.label} a rejoint l\'équipe.';
        return true;
      },
      err: (e) {
        error = e.message;
        return false;
      },
    );

    busy = false;
    notifyListeners();
    return ok;
  }

  Future<bool> save({
    required String name,
    required OrganizationType type,
    required String address,
  }) async {
    busy = true;
    error = null;
    info = null;
    notifyListeners();

    final res = await _useCases.saveMyOrganization(
      name: name,
      type: type,
      address: address,
    );

    final ok = res.when(
      ok: (org) {
        organization = org;
        info = 'Structure enregistrée.';
        return true;
      },
      err: (e) {
        error = e.message;
        return false;
      },
    );

    busy = false;
    notifyListeners();
    return ok;
  }

  void clearMessages() {
    if (error == null && info == null) return;
    error = null;
    info = null;
    notifyListeners();
  }
}
