import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_app/features/operator/application/operator_providers.dart';
import 'package:mobile_app/features/operator/presentation/operator_routes.dart';

import 'fake_operator_repository.dart';

/// Fixed "now" of every operator test: 2 Oct 2026, 10:00.
final testNow = DateTime(2026, 10, 2, 10);

/// Top of the stack, pushed routes included (`uri` ignores them in go_router 12).
String locationOf(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

/// Pumps the operator pages on a small router backed by [repo].
Future<GoRouter> pumpOperator(
  WidgetTester tester,
  FakeOperatorRepository repo, {
  String initial = '/operator/deliveries',
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  final router = GoRouter(
    initialLocation: initial,
    routes: [operatorShellRoute()],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        operatorRepositoryProvider.overrideWithValue(repo),
        operatorClockProvider.overrideWithValue(() => testNow),
        ...overrides,
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
  return router;
}
