import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';
import 'package:mobile_app/features/operator/presentation/operator_widgets.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

const _id = 5;

FakeOperatorRepository _repo(DeliveryPhysicalState state) =>
    FakeOperatorRepository(
      deliveries: [
        fakeDelivery(
          _id,
          state,
          buyer: 'Minera Andina',
          address: 'Av. Industrial 450',
          start: DateTime(2026, 10, 2, 9),
        ),
      ],
    );

Future<FakeOperatorRepository> _open(
  WidgetTester tester,
  DeliveryPhysicalState state,
) async {
  final repo = _repo(state);
  await pumpOperator(tester, repo, initial: '/operator/deliveries/$_id');
  return repo;
}

Finder get _cta => find.byType(OperatorCtaButton);

Future<void> _fillComplete(
  WidgetTester tester, {
  String volume = '780',
  String receiver = 'María Quispe',
}) async {
  await tester.enterText(find.byKey(const ValueKey('volume-field')), volume);
  await tester.enterText(
    find.byKey(const ValueKey('receiver-field')),
    receiver,
  );
}

void main() {
  testWidgets('loading shows a spinner', (tester) async {
    final repo = _repo(DeliveryPhysicalState.assigned)
      ..gate = Completer<void>();
    await pumpOperator(
      tester,
      repo,
      initial: '/operator/deliveries/$_id',
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Entrega #5'), findsOneWidget);
  });

  testWidgets('shows the delivery context', (tester) async {
    await _open(tester, DeliveryPhysicalState.assigned);
    expect(find.text('Entrega #5'), findsOneWidget);
    expect(find.text('Minera Andina'), findsOneWidget);
    expect(find.text('Av. Industrial 450'), findsOneWidget);
    expect(find.text('02/10 · 09:00–11:00'), findsOneWidget);
    expect(find.text('800 L'), findsOneWidget);
    expect(find.text('ABC-123'), findsOneWidget);
    expect(find.text('Asignada'), findsOneWidget);
  });

  testWidgets('the timeline marks the current step', (tester) async {
    await _open(tester, DeliveryPhysicalState.started);
    for (final step in ['Asignación', 'Salida', 'Llegada', 'Entrega']) {
      expect(find.text(step), findsOneWidget, reason: step);
    }
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(2));
  });

  group('primary action follows physicalState', () {
    testWidgets('ASSIGNED -> Iniciar entrega calls start', (tester) async {
      final repo = await _open(tester, DeliveryPhysicalState.assigned);
      expect(
        find.widgetWithText(OperatorCtaButton, 'Iniciar entrega'),
        findsOneWidget,
      );
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('start:$_id'));
      expect(find.text('En camino'), findsOneWidget);
      expect(
        find.widgetWithText(
          OperatorCtaButton,
          'Llegué: checklist de seguridad',
        ),
        findsOneWidget,
      );
    });

    testWidgets('STARTED -> the safety checklist, not a bare arrive', (
      tester,
    ) async {
      final repo = await _open(tester, DeliveryPhysicalState.started);
      expect(
        find.widgetWithText(
          OperatorCtaButton,
          'Llegué: checklist de seguridad',
        ),
        findsOneWidget,
      );
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(find.text('Confirmar e iniciar descarga'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('arrive')), isEmpty);
    });

    testWidgets('ARRIVED and DELIVERING -> Completar entrega', (tester) async {
      for (final s in [
        DeliveryPhysicalState.arrived,
        DeliveryPhysicalState.delivering,
      ]) {
        await _open(tester, s);
        expect(
          find.widgetWithText(OperatorCtaButton, 'Completar entrega'),
          findsOneWidget,
          reason: '$s',
        );
      }
    });

    testWidgets('the button is disabled while the call is in flight', (
      tester,
    ) async {
      final repo = _repo(DeliveryPhysicalState.assigned)
        ..actionGate = Completer<void>();
      await pumpOperator(tester, repo, initial: '/operator/deliveries/$_id');
      await tester.tap(_cta);
      await tester.pump();
      await tester.tap(_cta, warnIfMissed: false);
      await tester.pump();
      expect(repo.calls.where((c) => c.startsWith('start')), hasLength(1));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
        isNull,
      );
      repo.actionGate!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('completing', () {
    testWidgets('requires volume and receiver, shows inline errors', (
      tester,
    ) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un volumen mayor a 0.'), findsOneWidget);
      expect(find.text('Ingresa el nombre de quien recibe.'), findsOneWidget);
      await _fillComplete(tester, volume: '0');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un volumen mayor a 0.'), findsOneWidget);
      await _fillComplete(tester, receiver: '   ');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresa el nombre de quien recibe.'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('complete')), isEmpty);
    });

    testWidgets(
      'sends volume (comma accepted) and receiver, then shows result',
      (tester) async {
        final repo = await _open(tester, DeliveryPhysicalState.arrived);
        await tester.tap(_cta);
        await tester.pumpAndSettle();
        await _fillComplete(
          tester,
          volume: '780,5',
          receiver: '  María Quispe ',
        );
        await tester.tap(find.text('Confirmar entrega'));
        await tester.pumpAndSettle();
        expect(repo.calls, contains('complete:$_id:780.5:María Quispe'));
        expect(find.text('Completada'), findsOneWidget);
        expect(find.text('780,5 L'), findsOneWidget);
        expect(find.text('María Quispe'), findsOneWidget);
        expect(find.byType(OperatorCtaButton), findsNothing);
        expect(find.text('Reportar incidencia'), findsNothing);
      },
    );

    testWidgets('shows the unit and the requested volume', (tester) async {
      await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(find.text('Volumen entregado (L)'), findsOneWidget);
      expect(find.text('Solicitado: 800 L'), findsOneWidget);
      expect(find.text('L'), findsOneWidget, reason: 'unit suffix');
    });

    testWidgets('refuses more than the requested volume, accepts the limit', (
      tester,
    ) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      await _fillComplete(tester, volume: '800,5');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(
        find.text('El volumen no puede superar lo solicitado (800 L).'),
        findsOneWidget,
      );
      expect(repo.calls.where((c) => c.startsWith('complete')), isEmpty);
      await _fillComplete(tester, volume: '800');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('complete:$_id:800.0:María Quispe'));
    });

    testWidgets('text that is not a number is refused', (tester) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      for (final bad in ['abc', 'NaN', 'Infinity', '-5']) {
        await _fillComplete(tester, volume: bad);
        await tester.tap(find.text('Confirmar entrega'));
        await tester.pumpAndSettle();
        expect(
          find.text('Ingresa un volumen mayor a 0.'),
          findsOneWidget,
          reason: bad,
        );
      }
      expect(repo.calls.where((c) => c.startsWith('complete')), isEmpty);
    });

    testWidgets('the receiver needs at least 3 characters', (tester) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      await _fillComplete(tester, receiver: ' Al ');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(
        find.text('El nombre debe tener al menos 3 caracteres.'),
        findsOneWidget,
      );
      expect(repo.calls.where((c) => c.startsWith('complete')), isEmpty);
      await _fillComplete(tester, receiver: 'Ana');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('complete:$_id:780.0:Ana'));
    });

    testWidgets('without a known requested volume only "> 0" is checked', (
      tester,
    ) async {
      final repo = FakeOperatorRepository(
        deliveries: [
          fakeDelivery(_id, DeliveryPhysicalState.arrived, requested: null),
        ],
      );
      await pumpOperator(tester, repo, initial: '/operator/deliveries/$_id');
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(find.text('Solicitado: —'), findsOneWidget);
      await _fillComplete(tester, volume: '5000');
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('complete:$_id:5000.0:María Quispe'));
    });

    testWidgets('the receiver field stops at 120 characters', (tester) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      await _fillComplete(tester, receiver: 'x' * 121);
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('complete:$_id:780.0:${'x' * 120}'));
    });

    testWidgets('a 422 keeps the form open with an explanation', (
      tester,
    ) async {
      final repo = await _open(tester, DeliveryPhysicalState.arrived);
      repo.actionError = const OperatorFailure(
        OperatorFailureKind.volumeUnresolved,
      );
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      await _fillComplete(tester);
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          operatorFailureText(
            const OperatorFailure(OperatorFailureKind.volumeUnresolved),
          ),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('volume-field')), findsOneWidget);
      repo.actionError = null;
      await tester.tap(find.text('Confirmar entrega'));
      await tester.pumpAndSettle();
      expect(find.text('Completada'), findsOneWidget);
    });
  });

  group('read-only states', () {
    testWidgets('CANCELLED has no actions and says it is read-only', (
      tester,
    ) async {
      await _open(tester, DeliveryPhysicalState.cancelled);
      expect(find.text('Cancelada'), findsOneWidget);
      expect(
        find.text('Cancelada por el distribuidor. Solo lectura.'),
        findsOneWidget,
      );
      expect(find.byType(OperatorCtaButton), findsNothing);
      expect(find.text('Reportar incidencia'), findsNothing);
      expect(find.text('Salida'), findsNothing);
    });

    testWidgets('COMPLETED and FAILED have no actions', (tester) async {
      for (final s in [
        DeliveryPhysicalState.completed,
        DeliveryPhysicalState.failed,
      ]) {
        await _open(tester, s);
        expect(find.byType(OperatorCtaButton), findsNothing, reason: '$s');
        expect(find.text('Reportar incidencia'), findsNothing, reason: '$s');
      }
    });

    testWidgets('an unknown state offers no action', (tester) async {
      await _open(tester, DeliveryPhysicalState.unknown);
      expect(find.byType(OperatorCtaButton), findsNothing);
      expect(
        find.text('Estado no reconocido. Actualiza la app.'),
        findsOneWidget,
      );
    });
  });

  group('the delivery changed under the operator', () {
    testWidgets('404/409 on an action goes back to a reloaded list', (
      tester,
    ) async {
      final repo = _repo(DeliveryPhysicalState.assigned);
      final router = await pumpOperator(tester, repo);
      await tester.tap(find.text('Minera Andina'));
      await tester.pumpAndSettle();
      // The provider cancels it while the operator has it open.
      repo.onAction = () => repo.items = [
        repo.items.single.copyWith(state: DeliveryPhysicalState.cancelled),
      ];
      repo.actionError = const OperatorFailure(OperatorFailureKind.changed);
      final listReads = repo.calls.where((c) => c == 'list').length;
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/deliveries');
      expect(find.text(deliveryChangedNotice), findsOneWidget);
      expect(
        repo.calls.where((c) => c == 'list').length,
        greaterThan(listReads),
      );
      expect(find.text('Cancelada'), findsOneWidget);
    });

    testWidgets('a vanished delivery offers a way back', (tester) async {
      final repo = _repo(DeliveryPhysicalState.assigned);
      final router = await pumpOperator(
        tester,
        repo,
        initial: '/operator/deliveries/999',
      );
      expect(find.text('Esta entrega ya no está disponible.'), findsOneWidget);
      await tester.tap(find.text('Volver a mis entregas'));
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/deliveries');
    });

    testWidgets('a network error stays on the page and can be retried', (
      tester,
    ) async {
      final repo = await _open(tester, DeliveryPhysicalState.assigned);
      repo.actionError = const OperatorFailure(OperatorFailureKind.network);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(
        find.text(
          operatorFailureText(
            const OperatorFailure(OperatorFailureKind.network),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Asignada'), findsOneWidget);
      await tester.tap(_cta);
      await tester.pumpAndSettle();
      expect(find.text('En camino'), findsOneWidget);
    });
  });

  testWidgets('a load error shows Reintentar', (tester) async {
    final repo = _repo(DeliveryPhysicalState.assigned)
      ..readError = const OperatorFailure(OperatorFailureKind.network);
    await pumpOperator(tester, repo, initial: '/operator/deliveries/$_id');
    expect(find.text('No se pudo cargar la entrega.'), findsOneWidget);
    repo.readError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Entrega #5'), findsOneWidget);
  });
}
