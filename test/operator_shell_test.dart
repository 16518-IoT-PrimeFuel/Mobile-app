import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/gaps/data/notification_repository.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/presentation/operator_widgets.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

FakeOperatorRepository _repo() => FakeOperatorRepository(
  deliveries: [fakeDelivery(2, DeliveryPhysicalState.assigned)],
);

Finder get _nav => find.byType(OperatorBottomNav);
Finder _tab(String label) =>
    find.descendant(of: _nav, matching: find.text(label));

void main() {
  group('bottom bar', () {
    testWidgets('has Entregas, Alertas and Cuenta on the three tabs', (
      tester,
    ) async {
      for (final path in [
        '/operator/deliveries',
        '/operator/notifications',
        '/operator/account',
      ]) {
        await pumpOperator(tester, _repo(), initial: path);
        expect(_nav, findsOneWidget, reason: path);
        for (final label in ['Entregas', 'Alertas', 'Cuenta']) {
          expect(_tab(label), findsOneWidget, reason: '$path $label');
        }
      }
    });

    testWidgets('tapping a tab goes to its screen', (tester) async {
      final router = await pumpOperator(tester, _repo());
      await tester.tap(_tab('Alertas'));
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/notifications');
      await tester.tap(_tab('Cuenta'));
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/account');
      await tester.tap(_tab('Entregas'));
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/deliveries');
    });

    testWidgets('the delivery detail is full screen, without the bar', (
      tester,
    ) async {
      await pumpOperator(tester, _repo(), initial: '/operator/deliveries/2');
      expect(_nav, findsNothing);
    });

    testWidgets('the active tab is marked', (tester) async {
      await pumpOperator(tester, _repo(), initial: '/operator/account');
      final active = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('tab-account')),
          matching: find.byType(Icon),
        ),
      );
      final other = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('tab-alerts')),
          matching: find.byType(Icon),
        ),
      );
      expect(active.color, isNot(other.color));
    });
  });

  group('badge on Alertas', () {
    testWidgets('shows how many alerts are unread', (tester) async {
      final repo = _repo()
        ..notes = [
          fakeNote(1, NotificationType.deliveryAssigned, ref: 2),
          fakeNote(2, NotificationType.deliveryCancelled, ref: 4),
          fakeNote(3, NotificationType.other, read: true),
        ];
      await pumpOperator(tester, repo);
      final badge = find.byKey(const ValueKey('unread-badge'));
      expect(badge, findsOneWidget);
      expect(find.descendant(of: badge, matching: find.text('2')), findsOne);
    });

    testWidgets('no unread alerts means no badge', (tester) async {
      await pumpOperator(tester, _repo());
      expect(find.byKey(const ValueKey('unread-badge')), findsNothing);
    });

    testWidgets('follows the 60 second poll', (tester) async {
      final repo = _repo();
      await pumpOperator(tester, repo);
      repo.notes = [fakeNote(7, NotificationType.other)];
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(find.byKey(const ValueKey('unread-badge')), findsOneWidget);
    });
  });

  group('in-app notice for a new assignment', () {
    Future<FakeOperatorRepository> arrive(
      WidgetTester tester, {
      String initial = '/operator/deliveries',
    }) async {
      final repo = _repo()
        ..items = [
          fakeDelivery(2, DeliveryPhysicalState.assigned),
          fakeDelivery(
            9,
            DeliveryPhysicalState.assigned,
            buyer: 'Recién llegada',
          ),
        ];
      await pumpOperator(tester, repo, initial: initial);
      repo.notes = [
        fakeNote(
          5,
          NotificationType.deliveryAssigned,
          ref: 9,
          title: 'Nueva entrega asignada',
        ),
      ];
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return repo;
    }

    testWidgets('a snack bar announces it with a Ver action', (tester) async {
      await arrive(tester);
      expect(find.text('Nueva entrega asignada'), findsOneWidget);
      expect(find.text('Ver'), findsOneWidget);
    });

    testWidgets('Ver opens the new delivery', (tester) async {
      final repo = await arrive(tester);
      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
      expect(find.text('Entrega #9'), findsOneWidget);
      expect(repo.calls, contains('detail:9'));
    });

    testWidgets('it also shows on the delivery detail', (tester) async {
      await arrive(tester, initial: '/operator/deliveries/2');
      expect(find.text('Nueva entrega asignada'), findsOneWidget);
    });

    testWidgets('alerts already unread when opening are not announced', (
      tester,
    ) async {
      final repo = _repo()
        ..notes = [
          fakeNote(
            5,
            NotificationType.deliveryAssigned,
            ref: 2,
            title: 'Nueva entrega asignada',
          ),
        ];
      await pumpOperator(tester, repo);
      await tester.pump(const Duration(seconds: 60));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the list reloads and shows the new delivery', (tester) async {
      await arrive(tester);
      await tester.pumpAndSettle();
      expect(find.text('Recién llegada'), findsOneWidget);
    });
  });
}
