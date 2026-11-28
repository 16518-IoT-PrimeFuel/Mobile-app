import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/domain/auth/auth_repository.dart';
import 'package:mobile_app/domain/auth/auth_session.dart';
import 'package:mobile_app/domain/auth/sign_up_request.dart';
import 'package:mobile_app/features/auth/application/auth_providers.dart';
import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/application/operator_providers.dart';
import 'package:mobile_app/features/operator/data/api_operator_repository.dart';
import 'package:mobile_app/features/operator/data/mock_operator_repository.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';

DeliveryPhysicalState? _state(List<OperatorDelivery> l, int id) =>
    l.where((d) => d.id == id).map((d) => d.state).firstOrNull;

void main() {
  group('seed data', () {
    test('covers every state the operator can review', () async {
      final list = await MockOperatorRepository().deliveries();
      final states = list.map((d) => d.state).toSet();
      expect(
        states,
        containsAll([
          DeliveryPhysicalState.assigned,
          DeliveryPhysicalState.started,
          DeliveryPhysicalState.completed,
          DeliveryPhysicalState.failed,
          DeliveryPhysicalState.cancelled,
        ]),
      );
    });

    test('is ordered by window start with no-window deliveries last', () async {
      final list = await MockOperatorRepository().deliveries();
      final withWindow = list.where((d) => d.windowStart != null).toList();
      expect(
        withWindow.map((d) => d.windowStart!).toList(),
        [...withWindow.map((d) => d.windowStart!)]..sort(),
      );
      final firstNoWindow = list.indexWhere((d) => d.windowStart == null);
      expect(firstNoWindow, isNonNegative);
      expect(
        list.skip(firstNoWindow).every((d) => d.windowStart == null),
        isTrue,
      );
    });

    test(
      'has a DELIVERY_CANCELLED notification pointing at the cancelled one',
      () async {
        final repo = MockOperatorRepository();
        final cancelled = (await repo.deliveries()).firstWhere(
          (d) => d.state == DeliveryPhysicalState.cancelled,
        );
        final notes = await repo.notifications();
        final note = notes.firstWhere(
          (n) => n.type == NotificationType.deliveryCancelled,
        );
        expect(note.referenceId, cancelled.id);
        expect(note.read, isFalse);
        expect(
          notes.any((n) => n.type == NotificationType.deliveryAssigned),
          isTrue,
        );
        expect(
          (await repo.unreadNotifications()).length,
          notes.where((n) => !n.read).length,
        );
      },
    );
  });

  group('transitions follow the backend flow', () {
    test('ASSIGNED -> STARTED -> ARRIVED -> COMPLETED', () async {
      final repo = MockOperatorRepository();
      final id = (await repo.deliveries())
          .firstWhere((d) => d.state == DeliveryPhysicalState.assigned)
          .id;
      await repo.start(id);
      expect((await repo.delivery(id)).state, DeliveryPhysicalState.started);
      await repo.arrive(id);
      expect((await repo.delivery(id)).state, DeliveryPhysicalState.arrived);
      await repo.complete(id, deliveredVolume: 780, receiverName: ' María ');
      final done = await repo.delivery(id);
      expect(done.state, DeliveryPhysicalState.completed);
      expect(done.deliveredVolume, 780);
      expect(done.receiverName, 'María');
    });

    test('fail is allowed from ASSIGNED, STARTED and ARRIVED', () async {
      for (final from in [
        DeliveryPhysicalState.assigned,
        DeliveryPhysicalState.started,
        DeliveryPhysicalState.arrived,
      ]) {
        final repo = MockOperatorRepository();
        var d = (await repo.deliveries()).firstWhere((d) => d.isOpen);
        while (d.state != from) {
          if (d.state == DeliveryPhysicalState.assigned) await repo.start(d.id);
          if (d.state == DeliveryPhysicalState.started) await repo.arrive(d.id);
          d = await repo.delivery(d.id);
        }
        await repo.fail(d.id, 'Cliente ausente');
        expect((await repo.delivery(d.id)).state, DeliveryPhysicalState.failed);
      }
    });

    test('an invalid transition is a 409-style "changed" failure', () async {
      final repo = MockOperatorRepository();
      final list = await repo.deliveries();
      final assigned = list.firstWhere(
        (d) => d.state == DeliveryPhysicalState.assigned,
      );
      await expectLater(repo.arrive(assigned.id), throwsA(_changed));
      await expectLater(
        repo.complete(assigned.id, deliveredVolume: 1, receiverName: 'Ana'),
        throwsA(_changed),
      );
      for (final s in [
        DeliveryPhysicalState.completed,
        DeliveryPhysicalState.failed,
        DeliveryPhysicalState.cancelled,
      ]) {
        final id = list.firstWhere((d) => d.state == s).id;
        await expectLater(repo.start(id), throwsA(_changed), reason: '$s');
        await expectLater(repo.fail(id, 'x'), throwsA(_changed), reason: '$s');
      }
    });

    test('an unknown id is a 404-style "changed" failure', () async {
      final repo = MockOperatorRepository();
      await expectLater(repo.delivery(99999), throwsA(_changed));
      await expectLater(repo.start(99999), throwsA(_changed));
    });

    test('complete validates receiver and volume like the API', () async {
      final repo = MockOperatorRepository();
      final id = (await repo.deliveries())
          .firstWhere((d) => d.state == DeliveryPhysicalState.assigned)
          .id;
      await repo.start(id);
      await repo.arrive(id);
      for (final bad in <(double, String)>[
        (0, 'Ana'),
        (5, ''),
        (5, 'x' * 121),
      ]) {
        await expectLater(
          repo.complete(id, deliveredVolume: bad.$1, receiverName: bad.$2),
          throwsA(_invalid),
        );
      }
      expect(
        _state(await repo.deliveries(), id),
        DeliveryPhysicalState.arrived,
      );
    });

    test('marking a notification read updates the unread count', () async {
      final repo = MockOperatorRepository();
      final before = (await repo.unreadNotifications()).length;
      final unread = (await repo.notifications()).firstWhere((n) => !n.read);
      await repo.markNotificationRead(unread.id);
      expect((await repo.unreadNotifications()).length, before - 1);
    });
  });

  group('provider wiring', () {
    test('guest uses the mock, an operator session uses the API', () {
      final guest = _container(
        const AuthSession(username: 'Invitado', token: 'guest'),
      );
      expect(
        guest.read(operatorRepositoryProvider),
        isA<MockOperatorRepository>(),
      );
      final operator = _container(
        const AuthSession(
          username: 'ana',
          token: 't',
          roles: ['ROLE_OPERATOR'],
        ),
      );
      expect(
        operator.read(operatorRepositoryProvider),
        isA<ApiOperatorRepository>(),
      );
    });

    test('the mock keeps its state across reads in the same session', () async {
      final c = _container(
        const AuthSession(username: 'Invitado', token: 'guest'),
      );
      final repo = c.read(operatorRepositoryProvider);
      final id = (await repo.deliveries())
          .firstWhere((d) => d.state == DeliveryPhysicalState.assigned)
          .id;
      await repo.start(id);
      c.invalidate(operatorDeliveriesProvider);
      final list = await c.read(operatorDeliveriesProvider.future);
      expect(_state(list, id), DeliveryPhysicalState.started);
    });
  });
}

final _changed = isA<OperatorFailure>().having(
  (e) => e.kind,
  'kind',
  OperatorFailureKind.changed,
);
final _invalid = isA<OperatorFailure>().having(
  (e) => e.kind,
  'kind',
  OperatorFailureKind.invalid,
);

ProviderContainer _container(AuthSession session) {
  final c = ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(_Auth(session))],
  );
  addTearDown(c.dispose);
  if (session.token == 'guest') {
    c.read(authControllerProvider.notifier).continueAsGuest();
  } else {
    c
        .read(authControllerProvider.notifier)
        .signIn(
          username: session.username,
          password: 'Password1',
          rememberMe: false,
        );
  }
  return c;
}

class _Auth implements AuthRepository {
  _Auth(this.session);
  final AuthSession session;
  @override
  Future<AuthSession> signIn(
    String u,
    String p, {
    required bool rememberMe,
  }) async => session;
  @override
  Future<AuthSession?> restoreSession() async => null;
  @override
  Future<void> signUp(SignUpRequest request) async {}
  @override
  Future<void> requestPasswordReset(String email) async {}
  @override
  Future<void> resetPassword(String token, String newPassword) async {}
  @override
  Future<void> signOut() async {}
}
