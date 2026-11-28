import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/role_routing.dart';
import '../../auth/application/auth_providers.dart';
import '../../gaps/data/notification_repository.dart';
import '../data/api_operator_repository.dart';
import '../data/mock_operator_repository.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_repository.dart';

const _useMockOperator = bool.fromEnvironment(
  'USE_MOCK_OPERATOR',
  defaultValue: false,
);

/// The guest preview (`?role=operator`) runs on the in-memory mock; a real
/// session always talks to the API.
final operatorRepositoryProvider = Provider<OperatorRepository>((ref) {
  final session = ref.watch(authControllerProvider).session;
  if (_useMockOperator || isGuestSession(session)) {
    return MockOperatorRepository();
  }
  return ApiOperatorRepository(ref.watch(fullTankApiProvider));
});

final operatorDeliveriesProvider =
    FutureProvider.autoDispose<List<OperatorDelivery>>(
      (ref) => ref.watch(operatorRepositoryProvider).deliveries(),
    );

final operatorDeliveryProvider = FutureProvider.autoDispose
    .family<OperatorDelivery, int>(
      (ref, id) => ref.watch(operatorRepositoryProvider).delivery(id),
    );

final operatorNotificationsProvider =
    FutureProvider.autoDispose<List<NotificationItem>>(
      (ref) => ref.watch(operatorRepositoryProvider).notifications(),
    );

/// How often the unread alerts are polled while the operator area is open.
final operatorPollIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// Device clock, replaceable in tests.
final operatorClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// When the operator confirmed the safety checklist of each delivery. Memory
/// only (nothing is sent to the backend) and reset when the session changes.
final safetyChecklistsProvider = StateProvider<Map<int, DateTime>>((ref) {
  ref.watch(authControllerProvider.select((s) => s.session?.token));
  return const {};
});
