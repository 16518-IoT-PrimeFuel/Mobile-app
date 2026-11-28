import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../../../shared/theme/fulltank_theme.dart';
import '../application/operator_alerts.dart';
import '../application/operator_providers.dart';
import '../domain/incident.dart';
import '../domain/operator_delivery.dart';
import '../domain/operator_repository.dart';
import 'operator_actions.dart';
import 'operator_widgets.dart';

enum _SheetResult { done, changed }

class OperatorDeliveryDetailPage extends ConsumerStatefulWidget {
  const OperatorDeliveryDetailPage({required this.deliveryId, super.key});
  final int deliveryId;

  @override
  ConsumerState<OperatorDeliveryDetailPage> createState() =>
      _OperatorDeliveryDetailPageState();
}

class _OperatorDeliveryDetailPageState
    extends ConsumerState<OperatorDeliveryDetailPage> {
  bool _busy = false;

  int get _id => widget.deliveryId;
  OperatorRepository get _repo => ref.read(operatorRepositoryProvider);

  void _reload() {
    ref.invalidate(operatorDeliveryProvider(_id));
    ref.invalidate(operatorDeliveriesProvider);
    ref.read(operatorAlertsProvider.notifier).poll();
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() call, {String? success}) async {
    setState(() => _busy = true);
    try {
      await call();
      if (!mounted) return;
      _reload();
      if (success != null) _toast(success);
    } on OperatorFailure catch (error) {
      if (!mounted) return;
      if (error.kind == OperatorFailureKind.changed) {
        backToChangedList(context, ref);
      } else {
        _toast(operatorFailureText(error));
      }
    } catch (error) {
      if (mounted) _toast(operatorFailureText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete(OperatorDelivery delivery) async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CompleteSheet(delivery: delivery, repo: _repo),
    );
    if (!mounted) return;
    switch (result) {
      case _SheetResult.done:
        _reload();
        _toast('Entrega completada');
      case _SheetResult.changed:
        backToChangedList(context, ref);
      case null:
        break;
    }
  }

  Future<void> _report() async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IncidentSheet(deliveryId: _id, repo: _repo),
    );
    if (!mounted) return;
    switch (result) {
      case _SheetResult.done:
        _reload();
        _toast('Entrega marcada como fallida');
      case _SheetResult.changed:
        backToChangedList(context, ref);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final delivery = ref.watch(operatorDeliveryProvider(_id));
    return delivery.when(
      skipLoadingOnReload: true,
      loading: () => OperatorScaffold(
        title: 'Entrega #$_id',
        child: const Padding(
          padding: EdgeInsets.only(top: 64),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) => OperatorScaffold(
        title: 'Entrega #$_id',
        child:
            error is OperatorFailure &&
                error.kind == OperatorFailureKind.changed
            ? OperatorMessage(
                icon: Icons.info_outline,
                title: 'Esta entrega ya no está disponible.',
                actionLabel: 'Volver a mis entregas',
                onAction: () {
                  ref.invalidate(operatorDeliveriesProvider);
                  context.go(operatorHome);
                },
              )
            : OperatorMessage(
                icon: Icons.error_outline,
                error: true,
                title: 'No se pudo cargar la entrega.',
                actionLabel: 'Reintentar',
                onAction: () => ref.invalidate(operatorDeliveryProvider(_id)),
              ),
      ),
      data: _page,
    );
  }

  Widget _page(OperatorDelivery d) {
    final primary = _primaryAction(d.state);
    return OperatorScaffold(
      title: 'Entrega #${d.id}',
      subtitle: 'Pedido #${d.orderId}',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: DeliveryStatusChip(d.state),
        ),
      ],
      bottom: primary == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OperatorCtaButton(
                  label: primary.label,
                  busy: _busy,
                  onPressed: () => primary.run(d),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _report,
                  icon: const Icon(Icons.report_problem_outlined, size: 18),
                  label: const Text('Reportar incidencia'),
                  style: TextButton.styleFrom(
                    foregroundColor: FullTankColors.error,
                  ),
                ),
              ],
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Timeline(d.state),
          _Banner(d.state),
          _ChecklistRecord(_id),
          _InfoCard(d),
          if (d.state == DeliveryPhysicalState.completed) _ResultCard(d),
        ],
      ),
    );
  }

  ({String label, Future<void> Function(OperatorDelivery) run})? _primaryAction(
    DeliveryPhysicalState state,
  ) => switch (state) {
    DeliveryPhysicalState.assigned => (
      label: 'Iniciar entrega',
      run: (_) => _run(() => _repo.start(_id)),
    ),
    DeliveryPhysicalState.started => (
      label: 'Llegué: checklist de seguridad',
      run: (_) async => context.push('$operatorHome/$_id/checklist'),
    ),
    DeliveryPhysicalState.arrived || DeliveryPhysicalState.delivering => (
      label: 'Completar entrega',
      run: _complete,
    ),
    _ => null,
  };
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: FullTankColors.border),
    ),
    child: child,
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(color: FullTankColors.muted, fontSize: 14),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: FullTankColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.d);
  final OperatorDelivery d;

  @override
  Widget build(BuildContext context) => _Card(
    child: Column(
      children: [
        _Row('Cliente', d.buyerCompanyName ?? '—'),
        _Row('Dirección', d.deliveryAddress ?? '—'),
        _Row('Ventana', windowLabel(d.windowStart, d.windowEnd)),
        _Row('Solicitado', volumeLabel(d.requestedVolume, d.unit)),
        _Row('Cisterna', d.tankerPlate ?? '—'),
      ],
    ),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard(this.d);
  final OperatorDelivery d;

  @override
  Widget build(BuildContext context) => _Card(
    child: Column(
      children: [
        _Row('Entregado', volumeLabel(d.deliveredVolume, d.unit)),
        _Row('Recibió', d.receiverName ?? '—'),
      ],
    ),
  );
}

/// Why the delivery cannot be changed, for every state without actions.
class _Banner extends StatelessWidget {
  const _Banner(this.state);
  final DeliveryPhysicalState state;

  @override
  Widget build(BuildContext context) {
    final text = switch (state) {
      DeliveryPhysicalState.cancelled =>
        'Cancelada por el distribuidor. Solo lectura.',
      DeliveryPhysicalState.failed =>
        'Esta entrega quedó como fallida. Solo lectura.',
      DeliveryPhysicalState.unknown =>
        'Estado no reconocido. Actualiza la app.',
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final style = styleOf(state);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(style.icon, color: style.color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: style.color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.state);
  final DeliveryPhysicalState state;

  static const _steps = ['Asignación', 'Salida', 'Llegada', 'Entrega'];

  /// Index of the step the delivery is at; every step before it is done.
  int? get _current => switch (state) {
    DeliveryPhysicalState.assigned => 0,
    DeliveryPhysicalState.started => 1,
    DeliveryPhysicalState.arrived || DeliveryPhysicalState.delivering => 2,
    DeliveryPhysicalState.completed => 4,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final current = _current;
    if (current == null) return const SizedBox.shrink();
    return _Card(
      child: Column(
        children: [
          for (var i = 0; i < _steps.length; i++)
            _Step(
              label: _steps[i],
              icon: i < current
                  ? Icons.check_circle
                  : i == current
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: i <= current
                  ? FullTankColors.success
                  : FullTankColors.border,
              emphasized: i == current,
              last: i == _steps.length - 1,
            ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.label,
    required this.icon,
    required this.color,
    required this.emphasized,
    required this.last,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool emphasized;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            Icon(icon, size: 22, color: color),
            if (!last)
              Expanded(
                child: Container(width: 2, color: FullTankColors.border),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            label,
            style: TextStyle(
              color: FullTankColors.text,
              fontSize: 15,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Volume + receiver form. It runs the call itself so a 400/422 can be shown
/// next to the fields without closing the sheet.
class _CompleteSheet extends StatefulWidget {
  const _CompleteSheet({required this.delivery, required this.repo});
  final OperatorDelivery delivery;
  final OperatorRepository repo;

  @override
  State<_CompleteSheet> createState() => _CompleteSheetState();
}

class _CompleteSheetState extends State<_CompleteSheet> {
  final _volume = TextEditingController();
  final _receiver = TextEditingController();
  String? _volumeError;
  String? _receiverError;
  String? _submitError;
  bool _busy = false;

  @override
  void dispose() {
    _volume.dispose();
    _receiver.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final parsed = double.tryParse(_volume.text.trim().replaceAll(',', '.'));
    final requested = widget.delivery.requestedVolume;
    final receiver = _receiver.text.trim();
    final volume = parsed != null && parsed.isFinite && parsed > 0
        ? parsed
        : null;
    setState(() {
      _volumeError = volume == null
          ? 'Ingresa un volumen mayor a 0.'
          : requested != null && volume > requested
          ? 'El volumen no puede superar lo solicitado '
                '(${volumeLabel(requested, widget.delivery.unit)}).'
          : null;
      _receiverError = receiver.isEmpty
          ? 'Ingresa el nombre de quien recibe.'
          : receiver.length < minReceiverNameLength
          ? 'El nombre debe tener al menos $minReceiverNameLength caracteres.'
          : null;
      _submitError = null;
    });
    if (_volumeError != null || _receiverError != null) return;
    setState(() => _busy = true);
    try {
      await widget.repo.complete(
        widget.delivery.id,
        deliveredVolume: volume!,
        receiverName: receiver,
      );
      if (mounted) Navigator.of(context).pop(_SheetResult.done);
    } on OperatorFailure catch (error) {
      if (!mounted) return;
      if (error.kind == OperatorFailureKind.changed) {
        Navigator.of(context).pop(_SheetResult.changed);
      } else {
        setState(() {
          _busy = false;
          _submitError = operatorFailureText(error);
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _submitError = operatorFailureText(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requested = volumeLabel(
      widget.delivery.requestedVolume,
      widget.delivery.unit,
    );
    final unit = unitLabel(widget.delivery.unit);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Completar entrega',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('volume-field'),
              controller: _volume,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: unit.isEmpty
                    ? 'Volumen entregado'
                    : 'Volumen entregado ($unit)',
                suffixText: unit.isEmpty ? null : unit,
                helperText: 'Solicitado: $requested',
                errorText: _volumeError,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('receiver-field'),
              controller: _receiver,
              maxLength: maxReceiverNameLength,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nombre de quien recibe',
                errorText: _receiverError,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 18,
                    color: FullTankColors.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _submitError!,
                      style: const TextStyle(color: FullTankColors.error),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            OperatorCtaButton(
              label: 'Confirmar entrega',
              busy: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reason chips + comment. Runs the call itself so a failure stays next to the
/// form instead of closing it.
class _IncidentSheet extends StatefulWidget {
  const _IncidentSheet({required this.deliveryId, required this.repo});
  final int deliveryId;
  final OperatorRepository repo;

  @override
  State<_IncidentSheet> createState() => _IncidentSheetState();
}

class _IncidentSheetState extends State<_IncidentSheet> {
  final _comment = TextEditingController();
  String? _reason;
  bool _noReason = false;
  String? _commentError;
  String? _submitError;
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = incidentText(_reason, _comment.text);
    setState(() {
      _noReason = _reason == null;
      _commentError = _reason == incidentOther && text == null
          ? 'El comentario es obligatorio cuando el motivo es «Otro».'
          : null;
      _submitError = null;
    });
    if (text == null) return;
    setState(() => _busy = true);
    try {
      await widget.repo.fail(widget.deliveryId, text);
      if (mounted) Navigator.of(context).pop(_SheetResult.done);
    } on OperatorFailure catch (error) {
      if (!mounted) return;
      if (error.kind == OperatorFailureKind.changed) {
        Navigator.of(context).pop(_SheetResult.changed);
      } else {
        setState(() {
          _busy = false;
          _submitError = operatorFailureText(error);
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _submitError = operatorFailureText(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reportar incidencia',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FullTankColors.warningSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: FullTankColors.warning,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'La entrega quedará como fallida y no podrás retomarla.',
                    style: TextStyle(
                      color: FullTankColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final reason in incidentReasons)
                ChoiceChip(
                  label: Text(reason),
                  selected: _reason == reason,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() {
                          _reason = reason;
                          _noReason = false;
                        }),
                ),
            ],
          ),
          if (_noReason)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Elige un motivo.',
                style: TextStyle(color: FullTankColors.error),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('comment-field'),
            controller: _comment,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: _reason == incidentOther
                  ? 'Comentario (obligatorio)'
                  : 'Comentario (opcional)',
              errorText: _commentError,
              border: const OutlineInputBorder(),
            ),
          ),
          if (_submitError != null)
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
                      _submitError!,
                      style: const TextStyle(color: FullTankColors.error),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: FullTankColors.error,
                minimumSize: const Size.fromHeight(52),
              ),
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Reportar y marcar como fallida'),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('Volver'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Confirmation time of the safety checklist, when it was done in this session.
class _ChecklistRecord extends ConsumerWidget {
  const _ChecklistRecord(this.deliveryId);
  final int deliveryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = ref.watch(safetyChecklistsProvider)[deliveryId];
    if (at == null) return const SizedBox.shrink();
    return _Card(
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            color: FullTankColors.success,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Checklist de seguridad',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Text(
                  'Confirmado a las ${timeLabel(at)}',
                  style: const TextStyle(color: FullTankColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
