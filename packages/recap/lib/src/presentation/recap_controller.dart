import 'package:flutter/foundation.dart';
import 'package:vca_shared/vca_shared.dart';

import '../composition.dart';
import '../domain/entities/monthly_recap.dart';
import 'recap_opener.dart';

typedef RecapUrlOpener = Future<bool> Function(String url);

/// Contrôleur partagé de consultation et génération des Carnets du mois.
class RecapController extends ChangeNotifier {
  RecapController(
    this._useCases, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _selectedPeriodMonth = previousPeriodMonth(_now());
  }

  final RecapUseCases _useCases;
  final DateTime Function() _now;

  List<RecapResident> _residents = const [];
  String? _selectedResidentId;
  List<MonthlyRecap> _recaps = const [];
  late String _selectedPeriodMonth;

  bool _loadingResidents = false;
  bool _loadingRecaps = false;
  bool _generating = false;
  String? _openingPath;
  String? _error;
  String? _notice;

  List<RecapResident> get residents => _residents;
  String? get selectedResidentId => _selectedResidentId;
  List<MonthlyRecap> get recaps => _recaps;
  String get selectedPeriodMonth => _selectedPeriodMonth;
  List<String> get availableMonths => recentPeriodMonths(now: _now(), count: 12);

  bool get loadingResidents => _loadingResidents;
  bool get loadingRecaps => _loadingRecaps;
  bool get generating => _generating;
  String? get openingPath => _openingPath;
  String? get error => _error;
  String? get notice => _notice;

  void selectPeriodMonth(String periodMonth) {
    if (!isValidPeriodMonth(periodMonth)) return;
    if (_selectedPeriodMonth == periodMonth) return;
    _selectedPeriodMonth = periodMonth;
    notifyListeners();
  }

  Future<void> loadResidents(String ehpadId) async {
    _loadingResidents = true;
    _error = null;
    notifyListeners();

    final res = await _useCases.listEhpadResidents(ehpadId: ehpadId);
    _loadingResidents = false;

    switch (res) {
      case Ok(:final value):
        _residents = value;
        if (_residents.isEmpty) {
          _selectedResidentId = null;
          _recaps = const [];
          notifyListeners();
          return;
        }
        final stillExists = _residents.any((r) => r.id == _selectedResidentId);
        final nextId = stillExists ? _selectedResidentId! : _residents.first.id;
        _selectedResidentId = nextId;
        notifyListeners();
        await loadRecaps(nextId);
      case Err(:final error):
        _error = error.message;
        notifyListeners();
    }
  }

  Future<void> selectResident(String careRecipientId) async {
    _selectedResidentId = careRecipientId;
    _notice = null;
    notifyListeners();
    await loadRecaps(careRecipientId);
  }

  Future<void> loadRecaps(String careRecipientId) async {
    _selectedResidentId = careRecipientId;
    _loadingRecaps = true;
    _error = null;
    notifyListeners();

    final res = await _useCases.listMonthlyRecaps(
      careRecipientId: careRecipientId,
    );
    _loadingRecaps = false;

    switch (res) {
      case Ok(:final value):
        _recaps = value;
      case Err(:final error):
        _error = error.message;
    }
    notifyListeners();
  }

  Future<bool> generateSelectedMonth({String? careRecipientId}) async {
    final targetId = careRecipientId ?? _selectedResidentId;
    if (targetId == null || targetId.trim().isEmpty) {
      _error = 'Choisis une personne aidée avant de générer son Carnet du mois.';
      notifyListeners();
      return false;
    }

    _generating = true;
    _error = null;
    _notice = null;
    notifyListeners();

    final res = await _useCases.generateMonthlyRecap(
      careRecipientId: targetId,
      periodMonth: _selectedPeriodMonth,
    );
    _generating = false;

    switch (res) {
      case Ok(:final value):
        final updated = [
          value,
          ..._recaps.where((r) => r.periodMonth != value.periodMonth),
        ]..sort((a, b) => b.periodMonth.compareTo(a.periodMonth));
        _recaps = updated;
        _notice = 'Carnet du mois généré pour ${value.periodLabel}.';
        notifyListeners();
        return true;
      case Err(:final error):
        _error = error.message;
        notifyListeners();
        return false;
    }
  }

  Future<String?> openRecap(
    MonthlyRecap recap, {
    RecapUrlOpener? onOpenUrl,
  }) async {
    _openingPath = recap.storagePath;
    _error = null;
    _notice = null;
    notifyListeners();

    final res = await _useCases.getRecapDownloadUrl(
      storagePath: recap.storagePath,
    );
    _openingPath = null;

    switch (res) {
      case Ok(:final value):
        final opener = onOpenUrl ?? openRecapUrl;
        final opened = await opener(value);
        if (!opened) {
          _notice = 'Lien PDF prêt pour ${recap.periodLabel}.';
        }
        notifyListeners();
        return value;
      case Err(:final error):
        _error = error.message;
        notifyListeners();
        return null;
    }
  }
}
