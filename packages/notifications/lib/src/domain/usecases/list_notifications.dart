import 'package:vca_shared/vca_shared.dart';

import '../entities/app_notification.dart';
import '../repositories/notification_repository.dart';

typedef ListNotifications = Future<Result<List<AppNotification>>> Function();

ListNotifications makeListNotifications({
  required NotificationRepository repository,
}) {
  return () => repository.listNotifications();
}
