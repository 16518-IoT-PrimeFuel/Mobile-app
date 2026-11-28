import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/application/operator_alerts.dart';
import 'package:mobile_app/features/operator/application/operator_providers.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';

import 'support/fake_operator_repository.dart';

ProviderContainer _container(FakeOperatorRepository repo) {
  final c = ProviderContainer(
    overrides: [operatorRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(c.dispose);
  return c;
}

OperatorAlertsController _alerts(ProviderContainer c) =>
    c.read(operatorAlertsProvider.notifier);

void main() {
  test('loads the unread list as soon as it starts', () async {
    final repo = FakeOperatorRepository(
      notifications: [
        fakeNote(1, NotificationType.deliveryAssigned, ref: 7),
        fakeNote(2, NotificationType.other),
        fakeNote(3, NotificationType.other, read: true),
      ],
    );
    final c = _container(repo);
    c.read(operatorAlertsProvider);
    await pumpEventQueue();
    expect(c.read(operatorAlertsProvider).count, 2);
    expect(repo.calls.where((x) => x == 'unread'), hasLength(1));
  });

  test('assignments already unread at start are not announced', () async {
    final repo = FakeOperatorRepository(
      notifications: [fakeNote(1, NotificationType.deliveryAssigned, ref: 7)],
    );
    final c = _container(repo);
    c.read(operatorAlertsProvider);
    await pumpEventQueue();
    expect(c.read(operatorAlertsProvider).notice, isNull);
  });

  test(
    'a new DELIVERY_ASSIGNED raises one notice and updates the count',
    () async {
      final repo = FakeOperatorRepository();
      final c = _container(repo);
      c.read(operatorAlertsProvider);
      await pumpEventQueue();
      repo.notes = [
        fakeNote(
          5,
          NotificationType.deliveryAssigned,
          ref: 9,
          title: 'Nueva entrega asignada',
        ),
      ];
      await _alerts(c).poll();
      final state = c.read(operatorAlertsProvider);
      expect(state.count, 1);
      expect(state.notice?.id, 5);
      expect(state.notice?.referenceId, 9);

      _alerts(c).dismissNotice();
      expect(c.read(operatorAlertsProvider).notice, isNull);
      await _alerts(c).poll();
      expect(
        c.read(operatorAlertsProvider).notice,
        isNull,
        reason: 'the same alert is never announced twice',
      );
    },
  );

  test('other new alerts move the badge without a notice', () async {
    final repo = FakeOperatorRepository();
    final c = _container(repo);
    c.read(operatorAlertsProvider);
    await pumpEventQueue();
    repo.notes = [
      fakeNote(5, NotificationType.deliveryCancelled, ref: 9),
      fakeNote(6, NotificationType.other),
    ];
    await _alerts(c).poll();
    expect(c.read(operatorAlertsProvider).count, 2);
    expect(c.read(operatorAlertsProvider).notice, isNull);
  });

  test(
    'a failed poll keeps the last known alerts and does not throw',
    () async {
      final repo = FakeOperatorRepository(
        notifications: [fakeNote(1, NotificationType.other)],
      );
      final c = _container(repo);
      c.read(operatorAlertsProvider);
      await pumpEventQueue();
      repo.readError = const OperatorFailure(OperatorFailureKind.network);
      await _alerts(c).poll();
      expect(c.read(operatorAlertsProvider).count, 1);
    },
  );

  test('a new assignment reloads the deliveries list', () async {
    final repo = FakeOperatorRepository(
      deliveries: [fakeDelivery(1, DeliveryPhysicalState.assigned)],
    );
    final c = _container(repo);
    final sub = c.listen(operatorDeliveriesProvider, (_, __) {});
    addTearDown(sub.close);
    c.read(operatorAlertsProvider);
    await pumpEventQueue();
    final before = repo.calls.where((x) => x == 'list').length;
    repo.notes = [fakeNote(5, NotificationType.deliveryAssigned, ref: 2)];
    await _alerts(c).poll();
    await pumpEventQueue();
    expect(repo.calls.where((x) => x == 'list').length, greaterThan(before));
  });

  testWidgets('polls every 60 seconds while the app is open', (tester) async {
    final repo = FakeOperatorRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [operatorRepositoryProvider.overrideWithValue(repo)],
        child: Consumer(
          builder: (_, ref, __) {
            ref.watch(operatorAlertsProvider);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    int polls() => repo.calls.where((x) => x == 'unread').length;
    expect(polls(), 1);
    await tester.pump(const Duration(seconds: 59));
    expect(polls(), 1);
    await tester.pump(const Duration(seconds: 1));
    expect(polls(), 2);
    await tester.pump(const Duration(seconds: 60));
    expect(polls(), 3);
    // Leaving the operator area stops the polling.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 180));
    expect(polls(), 3);
  });

  test('the poll interval is 60 seconds by default', () {
    expect(
      ProviderContainer().read(operatorPollIntervalProvider),
      const Duration(seconds: 60),
    );
  });
}
