import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/data/api_client.dart';
import 'package:mobile_app/data/fulltank_api.dart';
import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/data/api_operator_repository.dart';

Map<String, dynamic> _n(int id, Object? type, {int? ref, bool read = false}) =>
    {
      'id': id,
      'type': type,
      'title': 'T$id',
      'message': 'M$id',
      'read': read,
      'referenceId': ref,
    };

void main() {
  test('delivery notification types carry their delivery id', () async {
    final repo = NotificationRepository(
      api: _Api(
        all: [
          _n(1, 'DELIVERY_ASSIGNED', ref: 58),
          _n(2, 'DELIVERY_CANCELLED', ref: 59, read: true),
        ],
      ),
    );
    final items = await repo.list(1);
    expect(items[0].type, NotificationType.deliveryAssigned);
    expect(items[0].referenceId, 58);
    expect(items[1].type, NotificationType.deliveryCancelled);
    expect(items[1].referenceId, 59);
    expect(items[1].read, isTrue);
  });

  test('known non-delivery types still parse', () async {
    final items = await NotificationRepository(
      api: _Api(all: [_n(1, 'ORDER_ACCEPTED'), _n(2, 'GENERAL')]),
    ).list(1);
    expect(items[0].type, NotificationType.other);
    expect(items[1].type, NotificationType.other);
  });

  test('unknown, missing or malformed types never break the list', () async {
    final items = await NotificationRepository(
      api: _Api(
        all: [
          _n(1, 'SOMETHING_FROM_THE_FUTURE', ref: 3),
          _n(2, null),
          _n(3, 42),
        ],
      ),
    ).list(1);
    expect(items, hasLength(3));
    expect(items.map((i) => i.type), everyElement(NotificationType.other));
    expect(items[0].referenceId, 3);
  });

  test('unread list comes from the unread endpoint', () async {
    final repo = NotificationRepository(
      api: _Api(unread: [_n(1, 'DELIVERY_ASSIGNED'), _n(2, 'GENERAL')]),
    );
    final unread = await repo.unread();
    expect(unread.map((n) => n.id), [1, 2]);
    expect(unread.first.type, NotificationType.deliveryAssigned);
  });

  test(
    'operator repository exposes notifications through the same API',
    () async {
      final api = _Api(
        all: [_n(1, 'DELIVERY_CANCELLED', ref: 9)],
        unread: [_n(1, 'DELIVERY_CANCELLED', ref: 9)],
      );
      final repo = ApiOperatorRepository(api);
      final items = await repo.notifications();
      expect(items.single.type, NotificationType.deliveryCancelled);
      expect((await repo.unreadNotifications()).single.referenceId, 9);
      await repo.markNotificationRead(1);
      expect(api.read, [1]);
    },
  );
}

class _Api extends FullTankApi {
  _Api({this.all = const [], this.unread = const []}) : super(ApiClient());
  final List<Map<String, dynamic>> all;
  final List<Map<String, dynamic>> unread;
  final read = <int>[];

  @override
  Future<dynamic> notificationsV2([int? userId]) async => all;
  @override
  Future<dynamic> notifications([int? userId]) async => all;
  @override
  Future<dynamic> unreadNotifications([int? userId]) async => unread;
  @override
  Future<dynamic> markNotificationRead(int id) async => read.add(id);
}
