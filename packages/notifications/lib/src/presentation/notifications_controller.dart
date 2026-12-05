import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/app_notification.dart';

class NotificationsController extends ChangeNotifier {
  NotificationsController(this._useCases);

  final NotificationsUseCases _useCases;

  List<AppNotification> notifications = const [];
  bool loading = false;
  String? error;
  String? simulatedReminder;

  int get badgeCount => notifications.length;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();

    final res = await _useCases.listNotifications();
    res.when(
      ok: (items) => notifications = items,
      err: (e) => error = e.message,
    );

    loading = false;
    notifyListeners();
  }

  void simulateReminder() {
    simulatedReminder =
        "Rappel (H-1) : n'oublie pas d'accompagner ton proche à son activité.";
    notifyListeners();
  }

  void dismissSimulatedReminder() {
    simulatedReminder = null;
    notifyListeners();
  }
}
