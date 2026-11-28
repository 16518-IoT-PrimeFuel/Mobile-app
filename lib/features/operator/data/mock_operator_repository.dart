import '../../gaps/data/notification_repository.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_repository.dart';

/// In-memory operator backend for the guest preview (`?role=operator`).
///
/// Mirrors the real contract: same order, same transitions, and the same
/// "changed" failure the API answers with 404/409.
class MockOperatorRepository implements OperatorRepository {
  MockOperatorRepository() {
    final today = DateTime.now();
    DateTime at(int dayOffset, int hour) =>
        DateTime(today.year, today.month, today.day + dayOffset, hour);
    OperatorDelivery row(
      int id,
      DeliveryPhysicalState state,
      String buyer,
      String address,
      double litres, {
      DateTime? start,
      double? delivered,
      String? receiver,
    }) => OperatorDelivery(
      id: id,
      orderId: 4000 + id,
      state: state,
      driverName: 'Ana Díaz',
      tankerPlate: 'ABC-123',
      scheduledDate: start?.toIso8601String().substring(0, 10),
      windowStart: start,
      windowEnd: start?.add(const Duration(hours: 2)),
      buyerCompanyName: buyer,
      deliveryAddress: address,
      requestedVolume: litres,
      unit: 'LITRE',
      deliveredVolume: delivered,
      receiverName: receiver,
    );
    // Same order the API gives: by window start, no window last.
    _deliveries = [
      row(
        106,
        DeliveryPhysicalState.failed,
        'Transportes Delta',
        'Planta Lurín, km 3',
        600,
        start: at(-1, 8),
      ),
      row(
        104,
        DeliveryPhysicalState.completed,
        'AgroNorte S.A.',
        'Fundo San José, km 12',
        800,
        start: at(-1, 14),
        delivered: 780,
        receiver: 'María Quispe',
      ),
      row(
        101,
        DeliveryPhysicalState.assigned,
        'Minera Andina SAC',
        'Av. Industrial 450, Callao',
        800,
        start: at(0, 9),
      ),
      row(
        102,
        DeliveryPhysicalState.started,
        'AgroNorte S.A.',
        'Fundo San José, km 12',
        1200,
        start: at(0, 12),
      ),
      row(
        105,
        DeliveryPhysicalState.cancelled,
        'Cementos B',
        'Cantera Norte, Puente Piedra',
        1500,
        start: at(1, 10),
      ),
      row(
        103,
        DeliveryPhysicalState.assigned,
        'Transportes Delta',
        'Planta Lurín, km 3',
        500,
      ),
    ];
  }

  late List<OperatorDelivery> _deliveries;

  final List<NotificationItem> _notifications = [
    const NotificationItem(
      id: 1,
      title: 'Entrega cancelada',
      detail: 'El distribuidor canceló una de tus entregas.',
      read: false,
      type: NotificationType.deliveryCancelled,
      referenceId: 105,
    ),
    const NotificationItem(
      id: 2,
      title: 'Nueva entrega asignada',
      detail: 'Tienes una nueva entrega asignada. Revísala en Mis entregas.',
      read: false,
      type: NotificationType.deliveryAssigned,
      referenceId: 101,
    ),
    const NotificationItem(
      id: 3,
      title: 'Nueva entrega asignada',
      detail: 'Tienes una nueva entrega asignada. Revísala en Mis entregas.',
      read: true,
      type: NotificationType.deliveryAssigned,
      referenceId: 103,
    ),
  ];

  @override
  Future<List<OperatorDelivery>> deliveries() async =>
      List.unmodifiable(_deliveries);

  @override
  Future<OperatorDelivery> delivery(int id) async => _find(id);

  @override
  Future<void> start(int id) async => _move(id, {
    DeliveryPhysicalState.assigned,
  }, DeliveryPhysicalState.started);

  @override
  Future<void> arrive(int id) async =>
      _move(id, {DeliveryPhysicalState.started}, DeliveryPhysicalState.arrived);

  @override
  Future<void> complete(
    int id, {
    required double deliveredVolume,
    required String receiverName,
  }) async {
    final receiver = checkedReceiver(deliveredVolume, receiverName);
    _move(
      id,
      {DeliveryPhysicalState.arrived, DeliveryPhysicalState.delivering},
      DeliveryPhysicalState.completed,
      deliveredVolume: deliveredVolume,
      receiverName: receiver,
    );
  }

  @override
  Future<void> fail(int id, String reason) async {
    checkedReason(reason);
    _move(id, {
      DeliveryPhysicalState.assigned,
      DeliveryPhysicalState.started,
      DeliveryPhysicalState.arrived,
      DeliveryPhysicalState.delivering,
    }, DeliveryPhysicalState.failed);
  }

  @override
  Future<List<NotificationItem>> notifications() async =>
      List.unmodifiable(_notifications);

  @override
  Future<List<NotificationItem>> unreadNotifications() async =>
      _notifications.where((n) => !n.read).toList();

  @override
  Future<void> markNotificationRead(int id) async {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index < 0) return;
    final n = _notifications[index];
    _notifications[index] = NotificationItem(
      id: n.id,
      title: n.title,
      detail: n.detail,
      read: true,
      type: n.type,
      referenceId: n.referenceId,
    );
  }

  OperatorDelivery _find(int id) {
    final index = _deliveries.indexWhere((d) => d.id == id);
    if (index < 0) throw const OperatorFailure(OperatorFailureKind.changed);
    return _deliveries[index];
  }

  void _move(
    int id,
    Set<DeliveryPhysicalState> from,
    DeliveryPhysicalState to, {
    double? deliveredVolume,
    String? receiverName,
  }) {
    if (!from.contains(_find(id).state)) {
      throw const OperatorFailure(OperatorFailureKind.changed);
    }
    _deliveries = [
      for (final d in _deliveries)
        d.id == id
            ? d.copyWith(
                state: to,
                deliveredVolume: deliveredVolume,
                receiverName: receiverName,
              )
            : d,
    ];
  }
}
