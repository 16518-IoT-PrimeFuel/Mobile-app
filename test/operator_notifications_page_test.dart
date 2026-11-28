import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

FakeOperatorRepository _repo() => FakeOperatorRepository(
  deliveries: [
    fakeDelivery(7, DeliveryPhysicalState.assigned, buyer: 'Minera Andina'),
    fakeDelivery(8, DeliveryPhysicalState.cancelled, buyer: 'Cementos B'),
  ],
  notifications: [
    fakeNote(
      1,
      NotificationType.deliveryCancelled,
      ref: 8,
      title: 'Entrega cancelada',
    ),
    fakeNote(
      2,
      NotificationType.deliveryAssigned,
      ref: 7,
      title: 'Nueva entrega asignada',
    ),
    fakeNote(3, NotificationType.other, read: true, title: 'Aviso general'),
  ],
);

Future<GoRouter> _open(WidgetTester tester, FakeOperatorRepository repo) =>
    pumpOperator(tester, repo, initial: '/operator/notifications');

void main() {
  testWidgets('loading shows a spinner', (tester) async {
    final repo = _repo()..gate = Completer<void>();
    await pumpOperator(
      tester,
      repo,
      initial: '/operator/notifications',
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Entrega cancelada'), findsOneWidget);
  });

  testWidgets('shows title and detail, marking unread ones', (tester) async {
    await _open(tester, _repo());
    expect(find.text('Alertas'), findsWidgets);
    expect(find.text('2 sin leer'), findsOneWidget);
    expect(find.text('Entrega cancelada'), findsOneWidget);
    expect(find.text('Nueva entrega asignada'), findsOneWidget);
    expect(find.text('Aviso general'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot-3')), findsNothing);
    Finder inTile(IconData icon) => find.descendant(
      of: find.byType(CircleAvatar),
      matching: find.byIcon(icon),
    );
    expect(inTile(Icons.cancel_outlined), findsOneWidget);
    expect(inTile(Icons.local_shipping_outlined), findsOneWidget);
  });

  testWidgets('empty state', (tester) async {
    await _open(tester, FakeOperatorRepository());
    expect(find.text('No tienes notificaciones'), findsOneWidget);
  });

  testWidgets('error state recovers with Reintentar', (tester) async {
    final repo = _repo()
      ..readError = const OperatorFailure(OperatorFailureKind.network);
    await _open(tester, repo);
    expect(
      find.text('No se pudieron cargar las notificaciones.'),
      findsOneWidget,
    );
    repo.readError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega cancelada'), findsOneWidget);
  });

  testWidgets(
    'tapping DELIVERY_ASSIGNED marks it read and opens the delivery',
    (tester) async {
      final repo = _repo();
      final router = await _open(tester, repo);
      await tester.tap(find.text('Nueva entrega asignada'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('read:2'));
      expect(locationOf(router), '/operator/deliveries/7');
      expect(find.text('Entrega #7'), findsOneWidget);
      expect(find.text('Iniciar entrega'), findsOneWidget);
    },
  );

  testWidgets('tapping DELIVERY_CANCELLED opens the delivery read-only', (
    tester,
  ) async {
    final repo = _repo();
    final router = await _open(tester, repo);
    await tester.tap(find.text('Entrega cancelada'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('read:1'));
    expect(locationOf(router), '/operator/deliveries/8');
    expect(
      find.text('Cancelada por el distribuidor. Solo lectura.'),
      findsOneWidget,
    );
    expect(find.text('Iniciar entrega'), findsNothing);
  });

  testWidgets('going back shows the notification as read', (tester) async {
    final repo = _repo();
    await _open(tester, repo);
    await tester.tap(find.text('Nueva entrega asignada'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('unread-dot-2')), findsNothing);
    expect(find.text('1 sin leer'), findsOneWidget);
  });

  testWidgets('an unrelated or unknown type is only marked read', (
    tester,
  ) async {
    final repo = _repo()
      ..notes = [
        fakeNote(5, NotificationType.other, ref: 7, title: 'Algo nuevo'),
      ];
    final router = await _open(tester, repo);
    await tester.tap(find.text('Algo nuevo'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('read:5'));
    expect(locationOf(router), '/operator/notifications');
  });

  testWidgets('a delivery notification without reference does not navigate', (
    tester,
  ) async {
    final repo = _repo()
      ..notes = [
        fakeNote(6, NotificationType.deliveryAssigned, title: 'Sin id'),
      ];
    final router = await _open(tester, repo);
    await tester.tap(find.text('Sin id'));
    await tester.pumpAndSettle();
    expect(locationOf(router), '/operator/notifications');
  });

  testWidgets('a read notification is not marked again', (tester) async {
    final repo = _repo();
    await _open(tester, repo);
    await tester.tap(find.text('Aviso general'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('read')), isEmpty);
  });

  testWidgets('a notification pointing to a vanished delivery is explained', (
    tester,
  ) async {
    final repo = _repo()
      ..notes = [fakeNote(9, NotificationType.deliveryAssigned, ref: 404)];
    await _open(tester, repo);
    await tester.tap(find.text('Aviso'));
    await tester.pumpAndSettle();
    expect(find.text('Esta entrega ya no está disponible.'), findsOneWidget);
  });
}
