/// Physical state of a delivery (`physicalState` of `ProviderDeliveryResource`).
///
/// The legacy `status` is not used: it reports `FAILED` for a cancelled
/// delivery, so only this field tells the two apart. [unknown] keeps the app
/// alive when the backend adds a state.
enum DeliveryPhysicalState {
  assigned,
  started,
  arrived,
  delivering,
  completed,
  failed,
  cancelled,
  unknown;

  static DeliveryPhysicalState fromApi(Object? value) => switch (value) {
    'ASSIGNED' => assigned,
    'STARTED' => started,
    'ARRIVED' => arrived,
    'DELIVERING' => delivering,
    'COMPLETED' => completed,
    'FAILED' => failed,
    'CANCELLED' => cancelled,
    _ => unknown,
  };
}

/// A delivery assigned to the signed-in operator
/// (`GET /api/operator/deliveries`).
class OperatorDelivery {
  const OperatorDelivery({
    required this.id,
    required this.orderId,
    required this.state,
    this.driverName,
    this.tankerPlate,
    this.scheduledDate,
    this.windowStart,
    this.windowEnd,
    this.buyerCompanyName,
    this.deliveryAddress,
    this.requestedVolume,
    this.unit,
    this.deliveredVolume,
    this.receiverName,
  });

  factory OperatorDelivery.fromJson(Map<String, dynamic> json) {
    final driver = json['driver'];
    final tanker = json['tanker'];
    return OperatorDelivery(
      id: _int(json['id']),
      orderId: _int(json['orderId']),
      state: DeliveryPhysicalState.fromApi(json['physicalState']),
      driverName: driver is Map
          ? '${driver['firstName'] ?? ''} ${driver['lastName'] ?? ''}'.trim()
          : null,
      tankerPlate: tanker is Map ? tanker['licensePlate'] as String? : null,
      scheduledDate: json['scheduledDate'] as String?,
      windowStart: _date(json['windowStart']),
      windowEnd: _date(json['windowEnd']),
      buyerCompanyName: json['buyerCompanyName'] as String?,
      deliveryAddress: json['deliveryAddress'] as String?,
      requestedVolume: _double(json['requestedVolume']),
      unit: json['unit'] as String?,
      deliveredVolume: _double(json['deliveredVolume']),
      receiverName: json['receiverName'] as String?,
    );
  }

  final int id;
  final int orderId;
  final DeliveryPhysicalState state;
  final String? driverName;
  final String? tankerPlate;
  final String? scheduledDate;
  final DateTime? windowStart;
  final DateTime? windowEnd;
  final String? buyerCompanyName;
  final String? deliveryAddress;
  final double? requestedVolume;
  final String? unit;
  final double? deliveredVolume;
  final String? receiverName;

  OperatorDelivery copyWith({
    DeliveryPhysicalState? state,
    double? deliveredVolume,
    String? receiverName,
  }) => OperatorDelivery(
    id: id,
    orderId: orderId,
    state: state ?? this.state,
    driverName: driverName,
    tankerPlate: tankerPlate,
    scheduledDate: scheduledDate,
    windowStart: windowStart,
    windowEnd: windowEnd,
    buyerCompanyName: buyerCompanyName,
    deliveryAddress: deliveryAddress,
    requestedVolume: requestedVolume,
    unit: unit,
    deliveredVolume: deliveredVolume ?? this.deliveredVolume,
    receiverName: receiverName ?? this.receiverName,
  );

  /// The operator can still act on it.
  bool get isOpen => switch (state) {
    DeliveryPhysicalState.assigned ||
    DeliveryPhysicalState.started ||
    DeliveryPhysicalState.arrived ||
    DeliveryPhysicalState.delivering => true,
    _ => false,
  };

  /// Finished for good: completed, failed or cancelled.
  bool get isTerminal => switch (state) {
    DeliveryPhysicalState.completed ||
    DeliveryPhysicalState.failed ||
    DeliveryPhysicalState.cancelled => true,
    _ => false,
  };

  static int _int(Object? v) => v is num ? v.toInt() : 0;
  static double? _double(Object? v) => v is num ? v.toDouble() : null;
  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;
}
