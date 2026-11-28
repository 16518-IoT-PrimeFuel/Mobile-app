import '../../../data/api_client.dart';
import '../../../data/fulltank_api.dart';
import '../../gaps/data/notification_repository.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_repository.dart';

class ApiOperatorRepository implements OperatorRepository {
  const ApiOperatorRepository(this.api);
  final FullTankApi api;

  @override
  Future<List<OperatorDelivery>> deliveries() => _guard(() async {
    final raw = await api.operatorDeliveries();
    if (raw is! List)
      throw const FormatException('Invalid deliveries response');
    return [
      for (final row in raw.whereType<Map>())
        OperatorDelivery.fromJson(Map<String, dynamic>.from(row)),
    ];
  });

  @override
  Future<OperatorDelivery> delivery(int id) => _guard(() async {
    final raw = await api.operatorDelivery(id);
    if (raw is! Map) throw const FormatException('Invalid delivery response');
    return OperatorDelivery.fromJson(Map<String, dynamic>.from(raw));
  });

  @override
  Future<void> start(int id) => _guard(() => api.startDelivery(id));

  @override
  Future<void> arrive(int id) => _guard(() => api.arriveDelivery(id));

  @override
  Future<void> complete(
    int id, {
    required double deliveredVolume,
    required String receiverName,
  }) async {
    final receiver = checkedReceiver(deliveredVolume, receiverName);
    await _guard(
      () => api.completeDelivery(
        id,
        deliveredVolume: deliveredVolume,
        receiverName: receiver,
      ),
    );
  }

  @override
  Future<void> fail(int id, String reason) async {
    final text = checkedReason(reason);
    await _guard(() => api.failDelivery(id, text));
  }

  NotificationRepository get _notifications => NotificationRepository(api: api);

  @override
  Future<List<NotificationItem>> notifications() =>
      _guard(() => _notifications.list(0));

  @override
  Future<List<NotificationItem>> unreadNotifications() =>
      _guard(_notifications.unread);

  @override
  Future<void> markNotificationRead(int id) =>
      _guard(() => _notifications.markRead(id));

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (error) {
      throw OperatorFailure(switch (error.statusCode) {
        404 || 409 => OperatorFailureKind.changed,
        400 => OperatorFailureKind.invalid,
        422 => OperatorFailureKind.volumeUnresolved,
        403 => OperatorFailureKind.forbidden,
        _ => OperatorFailureKind.unavailable,
      });
    } on FormatException {
      rethrow;
    } on OperatorFailure {
      rethrow;
    } catch (_) {
      throw const OperatorFailure(OperatorFailureKind.network);
    }
  }
}
