import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import '../application/operator_alerts.dart';
import '../application/operator_providers.dart';
import 'operator_widgets.dart';

/// 404/409 on an action: the delivery moved under the operator (for example
/// the provider cancelled it). Back to a reloaded list, with a notice.
void backToChangedList(BuildContext context, WidgetRef ref) {
  final messenger = ScaffoldMessenger.of(context);
  ref.invalidate(operatorDeliveriesProvider);
  ref.read(operatorAlertsProvider.notifier).poll();
  context.go(operatorHome);
  messenger.showSnackBar(const SnackBar(content: Text(deliveryChangedNotice)));
}
