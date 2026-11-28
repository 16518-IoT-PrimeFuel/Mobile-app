import '../../../data/api_client.dart';
import '../../../data/fulltank_api.dart';

/// Notification kinds the app reacts to. Every other backend type, known or
/// not, is [other] so a new type never breaks parsing.
enum NotificationType {
  deliveryAssigned,
  deliveryCancelled,
  other;

  static NotificationType fromApi(Object? value) => switch (value) {
    'DELIVERY_ASSIGNED' => deliveryAssigned,
    'DELIVERY_CANCELLED' => deliveryCancelled,
    _ => other,
  };
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.detail,
    required this.read,
    this.type = NotificationType.other,
    this.referenceId,
  });

  final int id;
  final String title;
  final String detail;
  final bool read;
  final NotificationType type;

  /// For delivery notifications, the delivery id.
  final int? referenceId;
}

class NotificationRepository {
  NotificationRepository({FullTankApi? api})
    : api = api ?? FullTankApi(ApiClient());
  final FullTankApi api;

  Future<List<NotificationItem>> list(int userId) async {
    final raw = await api.notificationsV2(userId);
    if (raw is! List) return const [];
    return raw.whereType<Map>().map(_map).toList();
  }

  /// `GET /api/me/notifications/unread`.
  Future<List<NotificationItem>> unread() async {
    final raw = await api.unreadNotifications();
    if (raw is! List) return const [];
    return raw.whereType<Map>().map(_map).toList();
  }

  Future<void> markRead(int id) => api.markNotificationRead(id);

  NotificationItem _map(Map raw) => NotificationItem(
    id: raw['id'] is num ? (raw['id'] as num).toInt() : 0,
    title: '${raw['title'] ?? 'Notificación'}',
    detail: '${raw['message'] ?? ''}',
    read: raw['read'] == true,
    type: NotificationType.fromApi(raw['type']),
    referenceId: raw['referenceId'] is num
        ? (raw['referenceId'] as num).toInt()
        : null,
  );
}
