import 'package:go_router/go_router.dart';

import '../../../app/role_routing.dart';
import 'operator_account_page.dart';
import 'operator_deliveries_page.dart';
import 'operator_delivery_detail_page.dart';
import 'operator_notifications_page.dart';
import 'operator_safety_checklist_page.dart';
import 'operator_shell.dart';

/// Every operator screen under one shell (alerts polling and notices).
/// Shared by the app router and the tests so they cannot drift apart.
ShellRoute operatorShellRoute() => ShellRoute(
  builder: (context, state, child) => OperatorShell(child: child),
  routes: [
    GoRoute(
      path: operatorHome,
      builder: (context, state) => const OperatorDeliveriesPage(),
      routes: [
        GoRoute(
          path: ':deliveryId',
          builder: (context, state) => OperatorDeliveryDetailPage(
            deliveryId:
                int.tryParse(state.pathParameters['deliveryId'] ?? '') ?? 0,
          ),
          routes: [
            GoRoute(
              path: 'checklist',
              builder: (context, state) => OperatorSafetyChecklistPage(
                deliveryId:
                    int.tryParse(state.pathParameters['deliveryId'] ?? '') ?? 0,
              ),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/operator/notifications',
      builder: (context, state) => const OperatorNotificationsPage(),
    ),
    GoRoute(
      path: '/operator/account',
      builder: (context, state) => const OperatorAccountPage(),
    ),
  ],
);
