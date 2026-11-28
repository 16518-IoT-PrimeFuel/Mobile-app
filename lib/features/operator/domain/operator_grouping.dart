import 'operator_delivery.dart';

/// List filters. Every state belongs to exactly one of them.
enum OperatorFilter {
  pending('Pendientes'),
  inProgress('En curso'),
  finished('Finalizadas');

  const OperatorFilter(this.label);
  final String label;

  bool matches(DeliveryPhysicalState state) => switch (state) {
    DeliveryPhysicalState.assigned => this == pending,
    DeliveryPhysicalState.started ||
    DeliveryPhysicalState.arrived ||
    DeliveryPhysicalState.delivering => this == inProgress,
    _ => this == finished,
  };
}

/// Day buckets of the list, in display order.
enum DaySection {
  today('Hoy'),
  upcoming('Próximas'),
  earlier('Anteriores');

  const DaySection(this.label);
  final String label;
}

class DeliverySection {
  const DeliverySection(this.section, this.items);
  final DaySection section;
  final List<OperatorDelivery> items;
}

/// Splits [deliveries] by the day of their window (device local time) and
/// orders each section by window start, no window last, then by id.
///
/// - today's window, or an overdue one that is still open (it must still be
///   done): Hoy
/// - a later day, or an open delivery without window: Próximas
/// - a finished delivery of a past day or without window: Anteriores
///
/// Empty sections are omitted. [filter] keeps one group of states.
List<DeliverySection> groupDeliveries(
  List<OperatorDelivery> deliveries,
  DateTime now, {
  OperatorFilter? filter,
}) {
  final today = DateTime(now.year, now.month, now.day);
  DaySection bucket(OperatorDelivery d) {
    final start = d.windowStart?.toLocal();
    if (start == null) {
      return d.isOpen ? DaySection.upcoming : DaySection.earlier;
    }
    final day = DateTime(start.year, start.month, start.day);
    if (day.isAfter(today)) return DaySection.upcoming;
    if (day == today || d.isOpen) return DaySection.today;
    return DaySection.earlier;
  }

  int byWindow(OperatorDelivery a, OperatorDelivery b) {
    final x = a.windowStart;
    final y = b.windowStart;
    if (x != null && y != null) {
      final c = x.compareTo(y);
      if (c != 0) return c;
    } else if (x != null || y != null) {
      return x == null ? 1 : -1;
    }
    return a.id.compareTo(b.id);
  }

  final shown = [
    for (final d in deliveries)
      if (filter == null || filter.matches(d.state)) d,
  ];
  return [
    for (final section in DaySection.values)
      if (shown.any((d) => bucket(d) == section))
        DeliverySection(
          section,
          shown.where((d) => bucket(d) == section).toList()..sort(byWindow),
        ),
  ];
}
