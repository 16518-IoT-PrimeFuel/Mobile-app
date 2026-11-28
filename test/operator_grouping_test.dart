import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_grouping.dart';

import 'support/fake_operator_repository.dart';

final _now = DateTime(2026, 10, 2, 10);

OperatorDelivery _d(int id, DeliveryPhysicalState state, DateTime? start) =>
    fakeDelivery(id, state, start: start);

List<int> _ids(List<DeliverySection> sections, DaySection which) => sections
    .where((s) => s.section == which)
    .expand((s) => s.items)
    .map((d) => d.id)
    .toList();

void main() {
  group('filters', () {
    test('Pendientes is ASSIGNED only', () {
      expect(
        {
          for (final s in DeliveryPhysicalState.values)
            s: OperatorFilter.pending.matches(s),
        }..removeWhere((_, v) => !v),
        {DeliveryPhysicalState.assigned: true},
      );
    });

    test('En curso is STARTED, ARRIVED and DELIVERING', () {
      final matching = DeliveryPhysicalState.values
          .where(OperatorFilter.inProgress.matches)
          .toSet();
      expect(matching, {
        DeliveryPhysicalState.started,
        DeliveryPhysicalState.arrived,
        DeliveryPhysicalState.delivering,
      });
    });

    test('Finalizadas is COMPLETED, FAILED, CANCELLED and unknown states', () {
      final matching = DeliveryPhysicalState.values
          .where(OperatorFilter.finished.matches)
          .toSet();
      expect(matching, {
        DeliveryPhysicalState.completed,
        DeliveryPhysicalState.failed,
        DeliveryPhysicalState.cancelled,
        DeliveryPhysicalState.unknown,
      });
    });

    test('every state belongs to exactly one filter', () {
      for (final s in DeliveryPhysicalState.values) {
        expect(OperatorFilter.values.where((f) => f.matches(s)), hasLength(1));
      }
    });
  });

  group('sections', () {
    test('today, later days and no window', () {
      final sections = groupDeliveries([
        _d(1, DeliveryPhysicalState.assigned, DateTime(2026, 10, 2, 9)),
        _d(2, DeliveryPhysicalState.assigned, DateTime(2026, 10, 3, 8)),
        _d(3, DeliveryPhysicalState.assigned, null),
      ], _now);
      expect(_ids(sections, DaySection.today), [1]);
      expect(_ids(sections, DaySection.upcoming), [2, 3]);
    });

    test('an overdue open delivery stays in Hoy: it still needs doing', () {
      final sections = groupDeliveries([
        _d(1, DeliveryPhysicalState.started, DateTime(2026, 10, 1, 8)),
      ], _now);
      expect(_ids(sections, DaySection.today), [1]);
    });

    test('finished deliveries of past days go to Anteriores, never to Hoy', () {
      final sections = groupDeliveries([
        _d(1, DeliveryPhysicalState.completed, DateTime(2026, 10, 1, 8)),
        _d(2, DeliveryPhysicalState.failed, null),
        _d(3, DeliveryPhysicalState.completed, DateTime(2026, 10, 2, 8)),
        _d(4, DeliveryPhysicalState.cancelled, DateTime(2026, 10, 4, 8)),
      ], _now);
      expect(_ids(sections, DaySection.earlier), [1, 2]);
      expect(_ids(sections, DaySection.today), [3]);
      expect(_ids(sections, DaySection.upcoming), [4]);
    });

    test('inside a section the window orders, no window goes last', () {
      final sections = groupDeliveries([
        _d(1, DeliveryPhysicalState.assigned, null),
        _d(2, DeliveryPhysicalState.assigned, DateTime(2026, 10, 5, 9)),
        _d(3, DeliveryPhysicalState.assigned, DateTime(2026, 10, 3, 9)),
        _d(4, DeliveryPhysicalState.assigned, null),
      ], _now);
      expect(_ids(sections, DaySection.upcoming), [3, 2, 1, 4]);
    });

    test(
      'sections come as Hoy, Próximas, Anteriores and empty ones vanish',
      () {
        final sections = groupDeliveries([
          _d(1, DeliveryPhysicalState.completed, DateTime(2026, 9, 1, 8)),
          _d(2, DeliveryPhysicalState.assigned, DateTime(2026, 10, 9, 8)),
          _d(3, DeliveryPhysicalState.assigned, DateTime(2026, 10, 2, 8)),
        ], _now);
        expect(sections.map((s) => s.section), [
          DaySection.today,
          DaySection.upcoming,
          DaySection.earlier,
        ]);
        expect(groupDeliveries(const [], _now), isEmpty);
      },
    );

    test('a filter keeps only its states', () {
      final list = [
        _d(1, DeliveryPhysicalState.assigned, DateTime(2026, 10, 2, 9)),
        _d(2, DeliveryPhysicalState.started, DateTime(2026, 10, 2, 11)),
        _d(3, DeliveryPhysicalState.completed, DateTime(2026, 10, 2, 8)),
      ];
      List<int> ids(OperatorFilter f) => groupDeliveries(
        list,
        _now,
        filter: f,
      ).expand((s) => s.items).map((d) => d.id).toList();
      expect(ids(OperatorFilter.pending), [1]);
      expect(ids(OperatorFilter.inProgress), [2]);
      expect(ids(OperatorFilter.finished), [3]);
    });

    test('labels', () {
      expect(DaySection.today.label, 'Hoy');
      expect(DaySection.upcoming.label, 'Próximas');
      expect(DaySection.earlier.label, 'Anteriores');
      expect(OperatorFilter.pending.label, 'Pendientes');
      expect(OperatorFilter.inProgress.label, 'En curso');
      expect(OperatorFilter.finished.label, 'Finalizadas');
    });
  });
}
