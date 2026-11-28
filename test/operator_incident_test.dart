import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/operator/domain/incident.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';
import 'package:mobile_app/features/operator/presentation/operator_widgets.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

const _reasons = [
  'Cliente ausente',
  'Acceso bloqueado',
  'Derrame o fuga',
  'Falla del camión',
  'Condiciones inseguras',
  'Otro',
];

const _open = 'Reportar incidencia';
const _send = 'Reportar y marcar como fallida';

Future<FakeOperatorRepository> _page(
  WidgetTester tester,
  DeliveryPhysicalState state,
) async {
  final repo = FakeOperatorRepository(
    deliveries: [fakeDelivery(5, state, buyer: 'Minera Andina')],
  );
  await pumpOperator(tester, repo, initial: '/operator/deliveries/5');
  return repo;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text(_open));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String reason) async {
  await tester.tap(find.widgetWithText(ChoiceChip, reason));
  await tester.pumpAndSettle();
}

Future<void> _comment(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('comment-field')), text);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.text(_send));
  await tester.tap(find.text(_send));
  await tester.pumpAndSettle();
}

List<String> _fails(FakeOperatorRepository repo) =>
    repo.calls.where((c) => c.startsWith('fail')).toList();

void main() {
  group('incidentText', () {
    test('joins reason and comment as "<Motivo>: <comentario>"', () {
      expect(
        incidentText('Cliente ausente', ' Nadie abrió '),
        'Cliente ausente: Nadie abrió',
      );
    });

    test('a blank comment sends the reason alone', () {
      expect(incidentText('Derrame o fuga', '  '), 'Derrame o fuga');
    });

    test('Otro needs a comment', () {
      expect(incidentText('Otro', ''), isNull);
      expect(incidentText('Otro', '   '), isNull);
      expect(incidentText('Otro', 'Se rompió'), 'Otro: Se rompió');
    });

    test('no reason, no text', () {
      expect(incidentText(null, 'algo'), isNull);
    });

    test('the six reasons are the product ones, in order', () {
      expect(incidentReasons, _reasons);
    });
  });

  group('availability', () {
    testWidgets('ASSIGNED, STARTED, ARRIVED and DELIVERING can report', (
      tester,
    ) async {
      for (final s in [
        DeliveryPhysicalState.assigned,
        DeliveryPhysicalState.started,
        DeliveryPhysicalState.arrived,
        DeliveryPhysicalState.delivering,
      ]) {
        await _page(tester, s);
        expect(find.text(_open), findsOneWidget, reason: '$s');
      }
    });

    testWidgets('finished and unknown states cannot', (tester) async {
      for (final s in [
        DeliveryPhysicalState.completed,
        DeliveryPhysicalState.failed,
        DeliveryPhysicalState.cancelled,
        DeliveryPhysicalState.unknown,
      ]) {
        await _page(tester, s);
        expect(find.text(_open), findsNothing, reason: '$s');
      }
    });
  });

  group('the sheet', () {
    testWidgets('lists the six reasons and warns the delivery will fail', (
      tester,
    ) async {
      await _page(tester, DeliveryPhysicalState.started);
      await _openSheet(tester);
      for (final r in _reasons) {
        expect(find.widgetWithText(ChoiceChip, r), findsOneWidget, reason: r);
      }
      expect(
        find.text('La entrega quedará como fallida y no podrás retomarla.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('Volver closes it without calling the API', (tester) async {
      final repo = await _page(tester, DeliveryPhysicalState.assigned);
      await _openSheet(tester);
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(_fails(repo), isEmpty);
      expect(find.text('Asignada'), findsOneWidget);
    });

    testWidgets('without a reason it asks for one', (tester) async {
      final repo = await _page(tester, DeliveryPhysicalState.assigned);
      await _openSheet(tester);
      await _submit(tester);
      expect(find.text('Elige un motivo.'), findsOneWidget);
      expect(_fails(repo), isEmpty);
    });
  });

  group('sending', () {
    testWidgets('a reason alone is enough, except Otro', (tester) async {
      final repo = await _page(tester, DeliveryPhysicalState.started);
      await _openSheet(tester);
      await _pick(tester, 'Cliente ausente');
      await _submit(tester);
      expect(_fails(repo), ['fail:5:Cliente ausente']);
      expect(find.text('Fallida'), findsOneWidget);
      expect(find.byType(OperatorCtaButton), findsNothing);
      expect(find.text(_open), findsNothing);
    });

    testWidgets('the comment is appended after the reason', (tester) async {
      final repo = await _page(tester, DeliveryPhysicalState.arrived);
      await _openSheet(tester);
      await _pick(tester, 'Acceso bloqueado');
      await _comment(tester, 'Portón cerrado con candado');
      await _submit(tester);
      expect(_fails(repo), [
        'fail:5:Acceso bloqueado: Portón cerrado con candado',
      ]);
    });

    testWidgets('Otro without comment is refused, with comment it goes', (
      tester,
    ) async {
      final repo = await _page(tester, DeliveryPhysicalState.assigned);
      await _openSheet(tester);
      await _pick(tester, 'Otro');
      await _submit(tester);
      expect(
        find.text('El comentario es obligatorio cuando el motivo es «Otro».'),
        findsOneWidget,
      );
      await _comment(tester, '   ');
      await _submit(tester);
      expect(_fails(repo), isEmpty);
      await _comment(tester, 'Se rompió la manguera');
      await _submit(tester);
      expect(_fails(repo), ['fail:5:Otro: Se rompió la manguera']);
    });

    for (final reason in _reasons.where((r) => r != 'Otro')) {
      testWidgets('sends "$reason"', (tester) async {
        final repo = await _page(tester, DeliveryPhysicalState.started);
        await _openSheet(tester);
        await _pick(tester, reason);
        await _comment(tester, 'detalle');
        await _submit(tester);
        expect(_fails(repo), ['fail:5:$reason: detalle']);
      });
    }

    testWidgets('changing the reason keeps the comment', (tester) async {
      final repo = await _page(tester, DeliveryPhysicalState.started);
      await _openSheet(tester);
      await _pick(tester, 'Derrame o fuga');
      await _comment(tester, 'Goteo en el acople');
      await _pick(tester, 'Falla del camión');
      await _submit(tester);
      expect(_fails(repo), ['fail:5:Falla del camión: Goteo en el acople']);
    });

    testWidgets('a network error keeps the sheet open to retry', (
      tester,
    ) async {
      final repo = await _page(tester, DeliveryPhysicalState.started);
      await _openSheet(tester);
      await _pick(tester, 'Condiciones inseguras');
      repo.actionError = const OperatorFailure(OperatorFailureKind.network);
      await _submit(tester);
      expect(
        find.text(
          operatorFailureText(
            const OperatorFailure(OperatorFailureKind.network),
          ),
        ),
        findsOneWidget,
      );
      expect(find.text(_send), findsOneWidget);
      await _submit(tester);
      expect(find.text('Fallida'), findsOneWidget);
    });

    testWidgets('404/409 goes back to the reloaded list with a notice', (
      tester,
    ) async {
      final repo = await _page(tester, DeliveryPhysicalState.started);
      await _openSheet(tester);
      await _pick(tester, 'Cliente ausente');
      repo.actionError = const OperatorFailure(OperatorFailureKind.changed);
      await _submit(tester);
      expect(find.text(deliveryChangedNotice), findsOneWidget);
      expect(find.text('Mis entregas'), findsOneWidget);
    });
  });
}
