import 'package:vca_shared/vca_shared.dart';

import '../entities/app_notification.dart';

abstract interface class NotificationRepository {
  Future<Result<List<AppNotification>>> listNotifications();
}
