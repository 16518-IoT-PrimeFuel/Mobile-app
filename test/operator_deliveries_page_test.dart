import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';
import 'package:mobile_app/features/operator/presentation/operator_widgets.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

FakeOperatorRepository _repo() => FakeOperatorRepository(
  deliveries: [
    fakeDelivery(
      1,
      DeliveryPhysicalState.completed,
      buyer: 'Terminada SA',
      start: DateTime(2026, 10, 1, 8),
      delivered: 780,
      receiver: 'María Quispe',
    ),
    fakeDelivery(
      2,
      DeliveryPhysicalState.assigned,
      buyer: 'Minera Andina',
      address: 'Av. Industrial 450',
      start: DateTime(2026, 10, 2, 9),
    ),
    fakeDelivery(3, DeliveryPhysicalState.started, buyer: 'AgroNorte'),
    fakeDelivery(
      4,
      DeliveryPhysicalState.cancelled,
      buyer: 'Cementos B',
      start: DateTime(2026, 10, 3, 10),
    ),
    fakeDelivery(5, DeliveryPhysicalState.failed, buyer: 'Delta'),
    fakeDelivery(
      6,
      DeliveryPhysicalState.delivering,
      buyer: 'Atrasada',
      start: DateTime(2026, 10, 1, 15),
    ),
  ],
);

void main() {
  testWidgets('shows a loading indicator while the list loads', (tester) async {
    final repo = _repo()..gate = Completer<void>();
    await pumpOperator(tester, repo, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Minera Andina'), findsOneWidget);
  });

  testWidgets('lists deliveries with a text + icon chip per state', (
    tester,
  ) async {
    await pumpOperator(tester, _repo());
    expect(find.text('Mis entregas'), findsOneWidget);
    for (final label in [
      'Asignada',
      'En camino',
      'Completada',
      'Cancelada',
      'Fallida',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Minera Andina'), findsOneWidget);
    expect(find.text('Av. Industrial 450'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('groups by day: Hoy, Próximas, Anteriores, ordered by window', (
    tester,
  ) async {
    await pumpOperator(tester, _repo());
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    for (final label in ['Hoy', 'Próximas', 'Anteriores']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Hoy: the overdue one (yesterday 15:00) before today 09:00.
    expect(y('Hoy'), lessThan(y('Atrasada')));
    expect(y('Atrasada'), lessThan(y('Minera Andina')));
    expect(y('Minera Andina'), lessThan(y('Próximas')));
    // Próximas: tomorrow's window before the one without window.
    expect(y('Próximas'), lessThan(y('Cementos B')));
    expect(y('Cementos B'), lessThan(y('AgroNorte')));
    expect(y('AgroNorte'), lessThan(y('Anteriores')));
    // Anteriores: yesterday's window before the one without window.
    expect(y('Anteriores'), lessThan(y('Terminada SA')));
    expect(y('Terminada SA'), lessThan(y('Delta')));
  });

  group('filters', () {
    Finder chip(String label) => find.widgetWithText(FilterChip, label);

    testWidgets('three chips, none selected: everything is shown', (
      tester,
    ) async {
      await pumpOperator(tester, _repo());
      for (final label in ['Pendientes', 'En curso', 'Finalizadas']) {
        expect(chip(label), findsOneWidget, reason: label);
        expect(tester.widget<FilterChip>(chip(label)).selected, isFalse);
      }
      expect(find.text('Terminada SA'), findsOneWidget);
      expect(find.text('Minera Andina'), findsOneWidget);
    });

    testWidgets('Pendientes keeps ASSIGNED only', (tester) async {
      await pumpOperator(tester, _repo());
      await tester.tap(chip('Pendientes'));
      await tester.pumpAndSettle();
      expect(find.text('Minera Andina'), findsOneWidget);
      for (final other in [
        'AgroNorte',
        'Atrasada',
        'Terminada SA',
        'Cementos B',
      ]) {
        expect(find.text(other), findsNothing, reason: other);
      }
    });

    testWidgets('En curso keeps started, arrived and delivering', (
      tester,
    ) async {
      await pumpOperator(tester, _repo());
      await tester.tap(chip('En curso'));
      await tester.pumpAndSettle();
      expect(find.text('AgroNorte'), findsOneWidget);
      expect(find.text('Atrasada'), findsOneWidget);
      expect(find.text('Minera Andina'), findsNothing);
      expect(find.text('Terminada SA'), findsNothing);
    });

    testWidgets('Finalizadas keeps completed, failed and cancelled', (
      tester,
    ) async {
      await pumpOperator(tester, _repo());
      await tester.tap(chip('Finalizadas'));
      await tester.pumpAndSettle();
      for (final shown in ['Terminada SA', 'Cementos B', 'Delta']) {
        expect(find.text(shown), findsOneWidget, reason: shown);
      }
      expect(find.text('Minera Andina'), findsNothing);
      expect(find.text('AgroNorte'), findsNothing);
    });

    testWidgets('tapping the selected chip clears the filter', (tester) async {
      await pumpOperator(tester, _repo());
      await tester.tap(chip('Pendientes'));
      await tester.pumpAndSettle();
      await tester.tap(chip('Pendientes'));
      await tester.pumpAndSettle();
      expect(find.text('Terminada SA'), findsOneWidget);
    });

    testWidgets('a filter with no match explains it and can be cleared', (
      tester,
    ) async {
      final repo = FakeOperatorRepository(
        deliveries: [fakeDelivery(1, DeliveryPhysicalState.assigned)],
      );
      await pumpOperator(tester, repo);
      await tester.tap(chip('Finalizadas'));
      await tester.pumpAndSettle();
      expect(find.text('No hay entregas en este filtro.'), findsOneWidget);
      await tester.tap(find.text('Quitar filtro'));
      await tester.pumpAndSettle();
      expect(find.text('Asignada'), findsOneWidget);
    });

    testWidgets('the filter survives a refresh', (tester) async {
      final repo = _repo();
      await pumpOperator(tester, repo);
      await tester.tap(chip('Pendientes'));
      await tester.pumpAndSettle();
      await tester.fling(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Terminada SA'), findsNothing);
      expect(find.text('Minera Andina'), findsOneWidget);
    });
  });

  testWidgets('a cancelled delivery is read-only and says so', (tester) async {
    await pumpOperator(tester, _repo());
    expect(
      find.text('Cancelada por el distribuidor. Solo lectura.'),
      findsOneWidget,
    );
  });

  testWidgets('a completed delivery shows delivered volume and receiver', (
    tester,
  ) async {
    await pumpOperator(tester, _repo());
    expect(find.textContaining('780 L'), findsWidgets);
    expect(find.textContaining('María Quispe'), findsOneWidget);
  });

  testWidgets('empty list shows an empty state with refresh', (tester) async {
    final repo = FakeOperatorRepository();
    await pumpOperator(tester, repo);
    expect(find.text('No tienes entregas asignadas'), findsOneWidget);
    expect(
      find.text('Cuando el distribuidor te asigne una, aparecerá aquí.'),
      findsOneWidget,
    );
    repo.items = [fakeDelivery(9, DeliveryPhysicalState.assigned)];
    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(find.text('No tienes entregas asignadas'), findsNothing);
    expect(find.text('Asignada'), findsOneWidget);
  });

  testWidgets('error shows a message and Reintentar recovers', (tester) async {
    final repo = _repo()
      ..readError = const OperatorFailure(OperatorFailureKind.network);
    await pumpOperator(tester, repo);
    expect(find.text('No se pudieron cargar tus entregas.'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    repo.readError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Minera Andina'), findsOneWidget);
  });

  testWidgets('pull to refresh reloads the list', (tester) async {
    final repo = _repo();
    await pumpOperator(tester, repo);
    repo.items = [
      fakeDelivery(8, DeliveryPhysicalState.assigned, buyer: 'Nueva'),
    ];
    await tester.fling(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Nueva'), findsOneWidget);
    expect(find.text('Minera Andina'), findsNothing);
  });

  testWidgets('the header no longer carries actions', (tester) async {
    await pumpOperator(tester, _repo());
    for (final tooltip in ['Actualizar', 'Notificaciones', 'Cerrar sesión']) {
      expect(find.byTooltip(tooltip), findsNothing, reason: tooltip);
    }
  });

  testWidgets('tapping a card opens its detail', (tester) async {
    final router = await pumpOperator(tester, _repo());
    await tester.tap(find.text('Minera Andina'));
    await tester.pumpAndSettle();
    expect(locationOf(router), '/operator/deliveries/2');
    expect(find.text('Entrega #2'), findsOneWidget);
  });

  testWidgets('a cancelled card still opens (read-only detail)', (
    tester,
  ) async {
    final router = await pumpOperator(tester, _repo());
    await tester.ensureVisible(find.text('Cementos B'));
    await tester.tap(find.text('Cementos B'));
    await tester.pumpAndSettle();
    expect(locationOf(router), '/operator/deliveries/4');
  });

  group('formatting', () {
    test('window label uses local time and says when there is none', () {
      expect(
        windowLabel(DateTime(2026, 10, 2, 9), DateTime(2026, 10, 2, 11)),
        '02/10 · 09:00–11:00',
      );
      expect(windowLabel(null, null), 'Sin ventana horaria');
      expect(windowLabel(DateTime(2026, 10, 2, 9), null), '02/10 · 09:00');
    });

    test('volume is shown in litres with Spanish grouping', () {
      expect(volumeLabel(800, 'LITRE'), '800 L');
      expect(volumeLabel(1200, 'LITRE'), '1.200 L');
      expect(volumeLabel(780.5, 'LITRE'), '780,5 L');
      expect(volumeLabel(null, 'LITRE'), '—');
      expect(volumeLabel(50, 'GALLON'), '50 GALLON');
    });
  });
}
