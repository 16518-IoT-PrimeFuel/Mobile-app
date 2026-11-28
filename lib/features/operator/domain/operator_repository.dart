import '../../gaps/data/notification_repository.dart';
import 'operator_delivery.dart';

/// Why an operator call failed, in terms the UI can act on.
enum OperatorFailureKind {
  /// 404 / 409: the delivery is gone, belongs to someone else or its state
  /// moved (for example the provider cancelled it). Reload and tell the user.
  changed,

  /// 400, or rejected locally before calling the backend.
  invalid,

  /// 422: the backend could not resolve the requested volume of the order.
  volumeUnresolved,

  /// 403: the session lacks `ROLE_OPERATOR`.
  forbidden,

  /// 5xx or any other HTTP error.
  unavailable,

  /// No connection.
  network,
}

class OperatorFailure implements Exception {
  const OperatorFailure(this.kind);
  final OperatorFailureKind kind;

  @override
  String toString() => 'OperatorFailure($kind)';
}

abstract class OperatorRepository {
  /// Every delivery of the operator, completed, failed and cancelled included,
  /// in backend order (`windowStart`, no window last).
  Future<List<OperatorDelivery>> deliveries();
  Future<OperatorDelivery> delivery(int id);

  /// ASSIGNED -> STARTED.
  Future<void> start(int id);

  /// STARTED -> ARRIVED.
  Future<void> arrive(int id);

  /// Closes the delivery. [receiverName] is mandatory for operators
  /// (1..120 characters after trimming).
  Future<void> complete(
    int id, {
    required double deliveredVolume,
    required String receiverName,
  });

  /// FAILED from ASSIGNED, STARTED or ARRIVED. [reason] is mandatory.
  Future<void> fail(int id, String reason);

  /// `GET /api/me/notifications`.
  Future<List<NotificationItem>> notifications();

  /// `GET /api/me/notifications/unread`.
  Future<List<NotificationItem>> unreadNotifications();

  Future<void> markNotificationRead(int id);
}

const minReceiverNameLength = 3;
const maxReceiverNameLength = 120;

/// Trimmed receiver name for a `complete` call, or [OperatorFailure] `invalid`
/// when the volume is not a finite positive number or the name is shorter than
/// [minReceiverNameLength] or longer than [maxReceiverNameLength]. Shared so the API and the mock reject the same input.
String checkedReceiver(double deliveredVolume, String receiverName) {
  final receiver = receiverName.trim();
  if (!deliveredVolume.isFinite ||
      deliveredVolume <= 0 ||
      receiver.length < minReceiverNameLength ||
      receiver.length > maxReceiverNameLength) {
    throw const OperatorFailure(OperatorFailureKind.invalid);
  }
  return receiver;
}

/// Trimmed failure reason, or `invalid` when empty.
String checkedReason(String reason) {
  final text = reason.trim();
  if (text.isEmpty) throw const OperatorFailure(OperatorFailureKind.invalid);
  return text;
}
