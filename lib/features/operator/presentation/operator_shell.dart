import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../application/operator_alerts.dart';

/// Frame of every operator screen. Being on screen keeps the alerts polling
/// alive and announces a new assignment wherever the operator is.
class OperatorShell extends ConsumerWidget {
  const OperatorShell({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(operatorAlertsProvider.select((a) => a.notice), (_, notice) {
      if (notice == null) return;
      final router = GoRouter.of(context);
      final delivery = notice.referenceId;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            notice.title.isEmpty ? 'Nueva entrega asignada' : notice.title,
          ),
          action: delivery == null
              ? null
              : SnackBarAction(
                  label: 'Ver',
                  onPressed: () => router.push('$operatorHome/$delivery'),
                ),
        ),
      );
      ref.read(operatorAlertsProvider.notifier).dismissNotice();
    });
    return child;
  }
}
