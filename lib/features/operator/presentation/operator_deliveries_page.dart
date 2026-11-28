import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../../../shared/theme/fulltank_theme.dart';
import '../../auth/application/auth_providers.dart';
import '../application/operator_alerts.dart';
import '../application/operator_providers.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_grouping.dart';
import 'operator_widgets.dart';

class OperatorDeliveriesPage extends ConsumerStatefulWidget {
  const OperatorDeliveriesPage({super.key});

  @override
  ConsumerState<OperatorDeliveriesPage> createState() =>
      _OperatorDeliveriesPageState();
}

class _OperatorDeliveriesPageState
    extends ConsumerState<OperatorDeliveriesPage> {
  /// null = no filter. Tapping the selected chip clears it.
  OperatorFilter? _filter;

  Future<void> _reload() async {
    ref.read(operatorAlertsProvider.notifier).poll();
    ref.invalidate(operatorDeliveriesProvider);
    try {
      await ref.read(operatorDeliveriesProvider.future);
    } catch (_) {
      // The error state of the list already tells the user.
    }
  }

  @override
  Widget build(BuildContext context) {
    final deliveries = ref.watch(operatorDeliveriesProvider);
    final preview = isGuestSession(ref.watch(authControllerProvider).session);

    return OperatorScaffold(
      title: 'Mis entregas',
      subtitle: deliveries.whenOrNull(
        data: (list) => '${list.where((d) => d.isOpen).length} por hacer',
      ),
      onRefresh: _reload,
      tab: OperatorTab.deliveries,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (preview) const _PreviewNotice(),
          deliveries.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: 64),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => OperatorMessage(
              icon: Icons.error_outline,
              error: true,
              title: 'No se pudieron cargar tus entregas.',
              actionLabel: 'Reintentar',
              onAction: _reload,
            ),
            data: (list) => list.isEmpty
                ? OperatorMessage(
                    icon: Icons.local_shipping_outlined,
                    title: 'No tienes entregas asignadas',
                    detail:
                        'Cuando el distribuidor te asigne una, aparecerá aquí.',
                    actionLabel: 'Actualizar',
                    onAction: _reload,
                  )
                : _content(list),
          ),
        ],
      ),
    );
  }

  Widget _content(List<OperatorDelivery> list) {
    final sections = groupDeliveries(
      list,
      ref.watch(operatorClockProvider)(),
      filter: _filter,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final f in OperatorFilter.values)
              FilterChip(
                label: Text(f.label),
                selected: _filter == f,
                onSelected: (on) => setState(() => _filter = on ? f : null),
              ),
          ],
        ),
        if (sections.isEmpty)
          OperatorMessage(
            icon: Icons.filter_list,
            title: 'No hay entregas en este filtro.',
            actionLabel: 'Quitar filtro',
            onAction: () => setState(() => _filter = null),
          ),
        for (final s in sections) ...[
          _SectionLabel(s.section.label),
          for (final d in s.items) _DeliveryCard(d),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        color: FullTankColors.muted,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        letterSpacing: .4,
      ),
    ),
  );
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard(this.delivery);
  final OperatorDelivery delivery;

  @override
  Widget build(BuildContext context) {
    final d = delivery;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push('$operatorHome/${d.id}'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: FullTankColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.buyerCompanyName ?? 'Entrega #${d.id}',
                            style: const TextStyle(
                              color: FullTankColors.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Entrega #${d.id} · Pedido #${d.orderId}',
                            style: const TextStyle(
                              color: FullTankColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    DeliveryStatusChip(d.state),
                  ],
                ),
                const SizedBox(height: 12),
                _Line(
                  Icons.place_outlined,
                  d.deliveryAddress ?? 'Sin dirección',
                ),
                const SizedBox(height: 6),
                _Line(Icons.schedule, windowLabel(d.windowStart, d.windowEnd)),
                const SizedBox(height: 6),
                _Line(
                  Icons.local_gas_station_outlined,
                  volumeLabel(d.requestedVolume, d.unit),
                ),
                if (d.state == DeliveryPhysicalState.completed) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Entregado: ${volumeLabel(d.deliveredVolume, d.unit)}'
                    '${d.receiverName == null ? '' : ' · Recibió ${d.receiverName}'}',
                    style: const TextStyle(
                      color: FullTankColors.success,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (d.state == DeliveryPhysicalState.cancelled) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Cancelada por el distribuidor. Solo lectura.',
                    style: TextStyle(
                      color: FullTankColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: FullTankColors.muted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: FullTankColors.text, fontSize: 14),
        ),
      ),
    ],
  );
}

class _PreviewNotice extends StatelessWidget {
  const _PreviewNotice();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: FullTankColors.primarySoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Row(
      children: [
        Icon(Icons.info_outline, size: 18, color: FullTankColors.primary),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            'Vista previa con datos de ejemplo. Nada se envía al servidor.',
            style: TextStyle(color: FullTankColors.primary, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
