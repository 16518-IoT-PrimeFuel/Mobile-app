import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/fulltank_theme.dart';
import '../application/operator_alerts.dart';
import '../application/operator_providers.dart';
import '../domain/operator_repository.dart';
import '../domain/safety_checklist.dart';
import 'operator_actions.dart';
import 'operator_widgets.dart';

/// Seven mandatory checks; only with all of them can the operator confirm the
/// arrival (`POST /arrive`). The checks themselves are not sent anywhere.
class OperatorSafetyChecklistPage extends ConsumerStatefulWidget {
  const OperatorSafetyChecklistPage({required this.deliveryId, super.key});
  final int deliveryId;

  @override
  ConsumerState<OperatorSafetyChecklistPage> createState() =>
      _OperatorSafetyChecklistPageState();
}

class _OperatorSafetyChecklistPageState
    extends ConsumerState<OperatorSafetyChecklistPage> {
  final _checked = List.filled(safetyChecklistItems.length, false);
  bool _busy = false;
  String? _error;

  int get _done => _checked.where((c) => c).length;
  bool get _complete => _done == _checked.length;

  Future<void> _confirm() async {
    final id = widget.deliveryId;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(operatorRepositoryProvider).arrive(id);
      if (!mounted) return;
      final at = ref.read(operatorClockProvider)();
      ref
          .read(safetyChecklistsProvider.notifier)
          .update((records) => {...records, id: at});
      ref.invalidate(operatorDeliveryProvider(id));
      ref.invalidate(operatorDeliveriesProvider);
      ref.read(operatorAlertsProvider.notifier).poll();
      context.pop();
    } on OperatorFailure catch (error) {
      if (!mounted) return;
      if (error.kind == OperatorFailureKind.changed) {
        backToChangedList(context, ref);
      } else {
        setState(() => _error = operatorFailureText(error));
      }
    } catch (error) {
      if (mounted) setState(() => _error = operatorFailureText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OperatorScaffold(
    title: 'Checklist de seguridad',
    subtitle: 'Entrega #${widget.deliveryId}',
    bottom: OperatorCtaButton(
      label: 'Confirmar e iniciar descarga',
      busy: _busy,
      onPressed: _complete ? _confirm : null,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Marca todos los puntos antes de descargar. Son obligatorios.',
          style: TextStyle(color: FullTankColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Text(
          '$_done de ${_checked.length} verificados',
          style: TextStyle(
            color: _complete ? FullTankColors.success : FullTankColors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < safetyChecklistItems.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: _checked[i]
                      ? FullTankColors.success
                      : FullTankColors.border,
                ),
              ),
              child: CheckboxListTile(
                key: ValueKey('check-$i'),
                value: _checked[i],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _checked[i] = value ?? false),
                title: Text(safetyChecklistItems[i]),
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: FullTankColors.success,
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 18,
                  color: FullTankColors.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: FullTankColors.error),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
