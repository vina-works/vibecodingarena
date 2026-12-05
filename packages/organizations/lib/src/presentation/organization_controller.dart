import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/organization.dart';

class OrganizationController extends ChangeNotifier {
  OrganizationController(this._useCases);

  final OrganizationsUseCases _useCases;

  Organization? organization;
  bool loading = false;
  bool busy = false;
  String? error;
  String? info;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    final res = await _useCases.getMyOrganization();
    res.when(
      ok: (org) => organization = org,
      err: (e) => error = e.message,
    );
    loading = false;
    notifyListeners();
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
