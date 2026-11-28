import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../../../shared/theme/fulltank_theme.dart';
import '../application/operator_alerts.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_repository.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String timeLabel(DateTime t) => _hm(t.toLocal());
String _hm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// Delivery window in the device's local time, `02/10 · 09:00–11:00`.
///
/// shortcut: assumes the window ends the same day it starts, upgrade when a
/// window can span midnight.
String windowLabel(DateTime? start, DateTime? end) {
  if (start == null) return 'Sin ventana horaria';
  final s = start.toLocal();
  final day = '${_two(s.day)}/${_two(s.month)}';
  return end == null
      ? '$day · ${_hm(s)}'
      : '$day · ${_hm(s)}–${_hm(end.toLocal())}';
}

/// `1.200 L`, `780,5 L`, `—` when unknown. Other units are shown as given.
String volumeLabel(double? volume, String? unit) {
  if (volume == null) return '—';
  final whole = volume == volume.roundToDouble();
  final fixed = volume.toStringAsFixed(whole ? 0 : 1);
  final parts = fixed.split('.');
  final grouped = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  final number = parts.length > 1 ? '$grouped,${parts[1]}' : grouped;
  return '$number ${unitLabel(unit)}'.trim();
}

/// `L` for litres, any other unit as the backend names it.
String unitLabel(String? unit) =>
    const {'LITRE', 'LITRES', 'LITER', 'LITERS'}.contains(unit)
    ? 'L'
    : (unit ?? '');

class DeliveryStateStyle {
  const DeliveryStateStyle(this.label, this.icon, this.color, this.background);
  final String label;
  final IconData icon;
  final Color color;
  final Color background;
}

DeliveryStateStyle styleOf(DeliveryPhysicalState state) => switch (state) {
  DeliveryPhysicalState.assigned => const DeliveryStateStyle(
    'Asignada',
    Icons.assignment_outlined,
    FullTankColors.primary,
    FullTankColors.primarySoft,
  ),
  DeliveryPhysicalState.started => const DeliveryStateStyle(
    'En camino',
    Icons.local_shipping_outlined,
    FullTankColors.warning,
    FullTankColors.warningSoft,
  ),
  DeliveryPhysicalState.arrived => const DeliveryStateStyle(
    'En destino',
    Icons.place_outlined,
    FullTankColors.warning,
    FullTankColors.warningSoft,
  ),
  DeliveryPhysicalState.delivering => const DeliveryStateStyle(
    'Descargando',
    Icons.water_drop_outlined,
    FullTankColors.warning,
    FullTankColors.warningSoft,
  ),
  DeliveryPhysicalState.completed => const DeliveryStateStyle(
    'Completada',
    Icons.check_circle_outline,
    FullTankColors.success,
    FullTankColors.successSoft,
  ),
  DeliveryPhysicalState.failed => const DeliveryStateStyle(
    'Fallida',
    Icons.report_problem_outlined,
    FullTankColors.error,
    FullTankColors.errorSoft,
  ),
  DeliveryPhysicalState.cancelled => const DeliveryStateStyle(
    'Cancelada',
    Icons.cancel_outlined,
    FullTankColors.textSecondary,
    FullTankColors.border,
  ),
  DeliveryPhysicalState.unknown => const DeliveryStateStyle(
    'Sin estado',
    Icons.help_outline,
    FullTankColors.textSecondary,
    FullTankColors.border,
  ),
};

/// State pill: text and icon, never colour alone.
class DeliveryStatusChip extends StatelessWidget {
  const DeliveryStatusChip(this.state, {super.key});
  final DeliveryPhysicalState state;

  @override
  Widget build(BuildContext context) {
    final style = styleOf(state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.color),
          const SizedBox(width: 5),
          Text(
            style.label,
            style: TextStyle(
              color: style.color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen frame: header with optional back, scrolling body and an optional
/// pinned [bottom] for the single primary action.
class OperatorScaffold extends StatelessWidget {
  const OperatorScaffold({
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.tab,
    this.onRefresh,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;
  final Widget? bottom;

  /// Top-level screens show the bottom bar with this tab active.
  final OperatorTab? tab;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final showBack = GoRouter.maybeOf(context)?.canPop() ?? false;
    final body = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: child,
    );
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: bottom == null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                children: [
                  if (showBack)
                    IconButton(
                      onPressed: context.pop,
                      icon: const Icon(Icons.arrow_back),
                      tooltip: 'Volver',
                    )
                  else
                    const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: FullTankColors.text,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: const TextStyle(
                              color: FullTankColors.muted,
                              fontSize: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
            Expanded(
              child: onRefresh == null
                  ? body
                  : RefreshIndicator(onRefresh: onRefresh!, child: body),
            ),
          ],
        ),
      ),
      bottomNavigationBar: tab != null
          ? OperatorBottomNav(active: tab!)
          : bottom == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: FullTankColors.border)),
                ),
                child: bottom,
              ),
            ),
    );
  }
}

/// Empty and error states: icon, one sentence and one action.
class OperatorMessage extends StatelessWidget {
  const OperatorMessage({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.detail,
    this.error = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final String actionLabel;
  final VoidCallback onAction;
  final bool error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 56),
    child: Column(
      children: [
        Icon(
          icon,
          size: 44,
          color: error ? FullTankColors.error : FullTankColors.muted,
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: FullTankColors.text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(
            detail!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: FullTankColors.muted, fontSize: 14),
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
      ],
    ),
  );
}

/// The orange primary action, full width, 48 px or taller.
class OperatorCtaButton extends StatelessWidget {
  const OperatorCtaButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: FullTankColors.cta,
        foregroundColor: FullTankColors.text,
        disabledBackgroundColor: FullTankColors.cta.withValues(alpha: .5),
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      child: busy
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Text(label),
    ),
  );
}

/// Message shown when the delivery changed under the operator.
const deliveryChangedNotice =
    'La entrega cambió. Actualizamos tu lista de entregas.';

/// User-facing text for an action failure that is not "changed".
String operatorFailureText(Object error) {
  if (error is OperatorFailure) {
    return switch (error.kind) {
      OperatorFailureKind.invalid =>
        'Revisa los datos: el volumen debe ser mayor a 0 y el receptor es obligatorio.',
      OperatorFailureKind.volumeUnresolved =>
        'No se pudo confirmar el volumen solicitado del pedido. Contacta al distribuidor.',
      OperatorFailureKind.forbidden =>
        'Tu cuenta no tiene permiso para esta acción.',
      OperatorFailureKind.network =>
        'Sin conexión. Revisa tu internet e inténtalo de nuevo.',
      _ => 'No se pudo completar la acción. Inténtalo de nuevo.',
    };
  }
  return 'No se pudo completar la acción. Inténtalo de nuevo.';
}

enum OperatorTab {
  deliveries('Entregas', Icons.local_shipping_outlined, operatorHome),
  alerts('Alertas', Icons.notifications_none, '/operator/notifications'),
  account('Cuenta', Icons.person_outline, '/operator/account');

  const OperatorTab(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}

/// Entregas / Alertas / Cuenta, with the unread count on Alertas.
class OperatorBottomNav extends ConsumerWidget {
  const OperatorBottomNav({required this.active, super.key});
  final OperatorTab active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(operatorAlertsProvider.select((a) => a.count));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: FullTankColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final tab in OperatorTab.values)
              Expanded(
                child: _NavItem(
                  tab: tab,
                  selected: tab == active,
                  badge: tab == OperatorTab.alerts ? unread : 0,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.selected,
    required this.badge,
  });

  final OperatorTab tab;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final color = selected ? FullTankColors.primary : FullTankColors.muted;
    return InkWell(
      key: ValueKey('tab-${tab.name}'),
      onTap: selected ? null : () => context.go(tab.path),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(tab.icon, size: 26, color: color),
                if (badge > 0)
                  Positioned(
                    right: -10,
                    top: -4,
                    child: Container(
                      key: const ValueKey('unread-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: FullTankColors.cta,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badge > 9 ? '9+' : '$badge',
                        style: const TextStyle(
                          color: FullTankColors.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tab.label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
