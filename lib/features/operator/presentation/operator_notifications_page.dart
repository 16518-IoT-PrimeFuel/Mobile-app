import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../../../shared/theme/fulltank_theme.dart';
import '../../gaps/data/notification_repository.dart';
import '../application/operator_alerts.dart';
import '../application/operator_providers.dart';
import 'operator_widgets.dart';

class OperatorNotificationsPage extends ConsumerWidget {
  const OperatorNotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(operatorNotificationsProvider);

    void reload() {
      ref.invalidate(operatorNotificationsProvider);
      ref.read(operatorAlertsProvider.notifier).poll();
    }

    Future<void> open(NotificationItem item) async {
      final isDelivery =
          item.type == NotificationType.deliveryAssigned ||
          item.type == NotificationType.deliveryCancelled;
      final delivery = isDelivery ? item.referenceId : null;
      if (!item.read) {
        try {
          await ref
              .read(operatorRepositoryProvider)
              .markNotificationRead(item.id);
        } catch (_) {
          // Not worth blocking the operator: it stays unread and shows again.
        }
        reload();
      }
      if (delivery != null && context.mounted) {
        await context.push('$operatorHome/$delivery');
      }
    }

    return OperatorScaffold(
      title: 'Alertas',
      tab: OperatorTab.alerts,
      subtitle: notes.whenOrNull(
        data: (list) => '${list.where((n) => !n.read).length} sin leer',
      ),
      onRefresh: () async => reload(),
      child: notes.when(
        skipLoadingOnReload: true,
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 64),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, __) => OperatorMessage(
          icon: Icons.error_outline,
          error: true,
          title: 'No se pudieron cargar las notificaciones.',
          actionLabel: 'Reintentar',
          onAction: reload,
        ),
        data: (list) => list.isEmpty
            ? OperatorMessage(
                icon: Icons.notifications_none,
                title: 'No tienes notificaciones',
                detail:
                    'Te avisaremos cuando te asignen o cancelen una entrega.',
                actionLabel: 'Actualizar',
                onAction: reload,
              )
            : Column(
                children: [
                  for (final item in list)
                    _Tile(item: item, onTap: () => open(item)),
                ],
              ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item, required this.onTap});
  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = switch (item.type) {
      NotificationType.deliveryAssigned => Icons.local_shipping_outlined,
      NotificationType.deliveryCancelled => Icons.cancel_outlined,
      NotificationType.other => Icons.notifications_none,
    };
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: FullTankColors.border)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: item.read
                  ? FullTankColors.border
                  : FullTankColors.warningSoft,
              child: Icon(
                icon,
                size: 20,
                color: item.read
                    ? FullTankColors.textSecondary
                    : FullTankColors.warning,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      color: FullTankColors.text,
                      fontSize: 16,
                      fontWeight: item.read ? FontWeight.w500 : FontWeight.w800,
                    ),
                  ),
                  if (item.detail.isNotEmpty)
                    Text(
                      item.detail,
                      style: const TextStyle(
                        color: FullTankColors.muted,
                        fontSize: 14,
                      ),
                    ),
                ],
              ),
            ),
            if (!item.read)
              Container(
                key: ValueKey('unread-dot-${item.id}'),
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: FullTankColors.cta,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
