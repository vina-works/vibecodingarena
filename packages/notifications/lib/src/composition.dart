import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_notification_repository.dart';
import 'domain/repositories/notification_repository.dart';
import 'domain/usecases/list_notifications.dart';

/// Seul fichier de la feature qui connaît les use cases ET la data.
class NotificationsUseCases {
  const NotificationsUseCases({required this.listNotifications});

  final ListNotifications listNotifications;

  factory NotificationsUseCases.fromRepository(
    NotificationRepository repository,
  ) =>
      NotificationsUseCases(
        listNotifications: makeListNotifications(repository: repository),
      );
}

NotificationsUseCases composeNotifications(SupabaseClient client) =>
    NotificationsUseCases.fromRepository(
      SupabaseNotificationRepository(client),
    );
