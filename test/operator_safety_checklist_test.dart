import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';
import 'package:mobile_app/features/operator/domain/safety_checklist.dart';
import 'package:mobile_app/features/operator/presentation/operator_widgets.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

const _items = [
  'EPP completo',
  'Extintor operativo a la mano',
  'Puesta a tierra del camión',
  'Zona señalizada con conos',
  'Mangueras, válvulas y acoples sin fugas',
  'Motor apagado y sin fuentes de ignición',
  'Zona de descarga despejada',
];

FakeOperatorRepository _repo([
  DeliveryPhysicalState state = DeliveryPhysicalState.started,
]) => FakeOperatorRepository(
  deliveries: [
    fakeDelivery(
      5,
      state,
      buyer: 'Minera Andina',
      start: DateTime(2026, 10, 2, 9),
    ),
  ],
);

Finder get _confirm =>
    find.widgetWithText(OperatorCtaButton, 'Confirmar e iniciar descarga');

/// Whether the real button underneath accepts taps (not null, not busy).
bool _enabled(WidgetTester tester) =>
    tester
        .widget<FilledButton>(
          find.descendant(
            of: find.byType(OperatorCtaButton),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed !=
    null;

Future<void> _openChecklist(
  WidgetTester tester,
  FakeOperatorRepository repo,
) async {
  await pumpOperator(tester, repo, initial: '/operator/deliveries/5');
  await tester.tap(find.text('Llegué: checklist de seguridad'));
  await tester.pumpAndSettle();
}

Future<void> _checkAll(WidgetTester tester) async {
  for (var i = 0; i < _items.length; i++) {
    await tester.ensureVisible(find.byKey(ValueKey('check-$i')));
    await tester.tap(find.byKey(ValueKey('check-$i')));
    await tester.pump();
  }
}

void main() {
  test('the checklist has the seven mandatory items, in order', () {
    expect(safetyChecklistItems, _items);
  });

  group('entry point', () {
    testWidgets(
      'STARTED shows "Llegué: checklist de seguridad" as primary action',
      (tester) async {
        await pumpOperator(tester, _repo(), initial: '/operator/deliveries/5');
        expect(
          find.widgetWithText(
            OperatorCtaButton,
            'Llegué: checklist de seguridad',
          ),
          findsOneWidget,
        );
        expect(find.text('Registrar llegada'), findsNothing);
      },
    );

    testWidgets('ASSIGNED still starts the delivery first', (tester) async {
      await pumpOperator(
        tester,
        _repo(DeliveryPhysicalState.assigned),
        initial: '/operator/deliveries/5',
      );
      expect(find.text('Iniciar entrega'), findsOneWidget);
      expect(find.text('Llegué: checklist de seguridad'), findsNothing);
    });

    testWidgets('opening it sends nothing to the backend', (tester) async {
      final repo = _repo();
      await _openChecklist(tester, repo);
      expect(find.text('Checklist de seguridad'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('arrive')), isEmpty);
    });
  });

  group('the screen', () {
    testWidgets('lists the seven items, all unchecked', (tester) async {
      await _openChecklist(tester, _repo());
      for (var i = 0; i < _items.length; i++) {
        await tester.ensureVisible(find.text(_items[i]));
        expect(find.text(_items[i]), findsOneWidget, reason: _items[i]);
        expect(
          tester
              .widget<CheckboxListTile>(find.byKey(ValueKey('check-$i')))
              .value,
          isFalse,
        );
      }
      expect(find.text('0 de 7 verificados'), findsOneWidget);
    });

    testWidgets('the button needs all seven checked', (tester) async {
      await _openChecklist(tester, _repo());
      expect(_enabled(tester), isFalse);
      for (var i = 0; i < 6; i++) {
        await tester.ensureVisible(find.byKey(ValueKey('check-$i')));
        await tester.tap(find.byKey(ValueKey('check-$i')));
        await tester.pump();
      }
      expect(find.text('6 de 7 verificados'), findsOneWidget);
      expect(_enabled(tester), isFalse);
      await tester.ensureVisible(find.byKey(const ValueKey('check-6')));
      await tester.tap(find.byKey(const ValueKey('check-6')));
      await tester.pump();
      expect(_enabled(tester), isTrue);
      await tester.tap(find.byKey(const ValueKey('check-2')));
      await tester.pump();
      expect(_enabled(tester), isFalse);
    });

    testWidgets('a disabled button never calls the API', (tester) async {
      final repo = _repo();
      await _openChecklist(tester, repo);
      await tester.tap(_confirm, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.startsWith('arrive')), isEmpty);
    });
  });

  group('confirming', () {
    testWidgets('calls /arrive, returns to the detail and shows the time', (
      tester,
    ) async {
      final repo = _repo();
      await _openChecklist(tester, repo);
      await _checkAll(tester);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c.startsWith('arrive')), ['arrive:5']);
      expect(find.text('Entrega #5'), findsOneWidget);
      expect(find.text('En destino'), findsOneWidget);
      expect(
        find.widgetWithText(OperatorCtaButton, 'Completar entrega'),
        findsOneWidget,
      );
      expect(find.text('Checklist de seguridad'), findsOneWidget);
      expect(find.text('Confirmado a las 10:00'), findsOneWidget);
    });

    testWidgets('the record stays in memory while the app runs', (
      tester,
    ) async {
      final repo = _repo();
      final router = await pumpOperator(
        tester,
        repo,
        initial: '/operator/deliveries/5',
      );
      await tester.tap(find.text('Llegué: checklist de seguridad'));
      await tester.pumpAndSettle();
      await _checkAll(tester);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      router.go('/operator/deliveries');
      await tester.pumpAndSettle();
      router.go('/operator/deliveries/5');
      await tester.pumpAndSettle();
      expect(find.text('Confirmado a las 10:00'), findsOneWidget);
    });

    testWidgets('a delivery without checklist shows no record', (tester) async {
      await pumpOperator(
        tester,
        _repo(DeliveryPhysicalState.arrived),
        initial: '/operator/deliveries/5',
      );
      expect(find.textContaining('Confirmado a las'), findsNothing);
    });

    testWidgets('the button is busy while the call is in flight', (
      tester,
    ) async {
      final repo = _repo()..actionGate = Completer<void>();
      await _openChecklist(tester, repo);
      await _checkAll(tester);
      await tester.tap(_confirm);
      await tester.pump();
      expect(_enabled(tester), isFalse);
      await tester.tap(find.byType(OperatorCtaButton), warnIfMissed: false);
      await tester.pump();
      expect(repo.calls.where((c) => c.startsWith('arrive')), hasLength(1));
      repo.actionGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a failure keeps the page and the checks, and can be retried', (
      tester,
    ) async {
      final repo = _repo();
      await _openChecklist(tester, repo);
      await _checkAll(tester);
      repo.actionError = const OperatorFailure(OperatorFailureKind.network);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(
        find.text(
          operatorFailureText(
            const OperatorFailure(OperatorFailureKind.network),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('7 de 7 verificados'), findsOneWidget);
      expect(_enabled(tester), isTrue);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(find.text('En destino'), findsOneWidget);
      expect(find.text('Confirmado a las 10:00'), findsOneWidget);
    });

    testWidgets('no record is kept when the backend refuses', (tester) async {
      final repo = _repo();
      await _openChecklist(tester, repo);
      await _checkAll(tester);
      repo.actionError = const OperatorFailure(OperatorFailureKind.changed);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(find.text(deliveryChangedNotice), findsOneWidget);
      expect(find.text('Mis entregas'), findsOneWidget);
    });
  });
}
