import 'dart:async';

import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';

OperatorDelivery fakeDelivery(
  int id,
  DeliveryPhysicalState state, {
  String buyer = 'Comprador SAC',
  String address = 'Planta Lima',
  DateTime? start,
  double? requested = 800,
  double? delivered,
  String? receiver,
}) => OperatorDelivery(
  id: id,
  orderId: 100 + id,
  state: state,
  tankerPlate: 'ABC-123',
  windowStart: start,
  windowEnd: start?.add(const Duration(hours: 2)),
  buyerCompanyName: buyer,
  deliveryAddress: address,
  requestedVolume: requested,
  unit: 'LITRE',
  deliveredVolume: delivered,
  receiverName: receiver,
);

NotificationItem fakeNote(
  int id,
  NotificationType type, {
  int? ref,
  bool read = false,
  String title = 'Aviso',
}) => NotificationItem(
  id: id,
  title: title,
  detail: 'Detalle $id',
  read: read,
  type: type,
  referenceId: ref,
);

/// Scriptable repository: records calls, can fail or wait on demand.
class FakeOperatorRepository implements OperatorRepository {
  FakeOperatorRepository({
    List<OperatorDelivery>? deliveries,
    List<NotificationItem>? notifications,
  }) : items = deliveries ?? [],
       notes = notifications ?? [];

  List<OperatorDelivery> items;
  List<NotificationItem> notes;
  final calls = <String>[];

  /// Fails the next list/detail read when set.
  Object? readError;

  /// Fails the next action when set (cleared after it fires).
  Object? actionError;

  /// Runs inside an action, after the call is recorded and before it applies.
  void Function()? onAction;

  /// When set, reads wait for it.
  Completer<void>? gate;

  /// When set, actions wait for it (after being recorded).
  Completer<void>? actionGate;

  Future<void> _wait() async {
    if (gate != null) await gate!.future;
  }

  void _checkRead() {
    final error = readError;
    if (error != null) throw error;
  }

  Future<void> _act(
    String call,
    int id,
    DeliveryPhysicalState? to, {
    double? volume,
    String? receiver,
  }) async {
    calls.add(call);
    onAction?.call();
    if (actionGate != null) await actionGate!.future;
    final error = actionError;
    if (error != null) {
      actionError = null;
      throw error;
    }
    if (to != null) {
      items = [
        for (final d in items)
          d.id == id
              ? d.copyWith(
                  state: to,
                  deliveredVolume: volume,
                  receiverName: receiver,
                )
              : d,
      ];
    }
  }

  @override
  Future<List<OperatorDelivery>> deliveries() async {
    calls.add('list');
    await _wait();
    _checkRead();
    return List.of(items);
  }

  @override
  Future<OperatorDelivery> delivery(int id) async {
    calls.add('detail:$id');
    await _wait();
    _checkRead();
    final found = items.where((d) => d.id == id);
    if (found.isEmpty) throw const OperatorFailure(OperatorFailureKind.changed);
    return found.first;
  }

  @override
  Future<void> start(int id) =>
      _act('start:$id', id, DeliveryPhysicalState.started);

  @override
  Future<void> arrive(int id) =>
      _act('arrive:$id', id, DeliveryPhysicalState.arrived);

  @override
  Future<void> complete(
    int id, {
    required double deliveredVolume,
    required String receiverName,
  }) => _act(
    'complete:$id:$deliveredVolume:$receiverName',
    id,
    DeliveryPhysicalState.completed,
    volume: deliveredVolume,
    receiver: receiverName.trim(),
  );

  @override
  Future<void> fail(int id, String reason) =>
      _act('fail:$id:$reason', id, DeliveryPhysicalState.failed);

  @override
  Future<List<NotificationItem>> notifications() async {
    calls.add('notifications');
    await _wait();
    _checkRead();
    return List.of(notes);
  }

  @override
  Future<List<NotificationItem>> unreadNotifications() async {
    calls.add('unread');
    _checkRead();
    return notes.where((n) => !n.read).toList();
  }

  @override
  Future<void> markNotificationRead(int id) async {
    calls.add('read:$id');
    notes = [
      for (final n in notes)
        n.id == id
            ? NotificationItem(
                id: n.id,
                title: n.title,
                detail: n.detail,
                read: true,
                type: n.type,
                referenceId: n.referenceId,
              )
            : n,
    ];
  }
}
