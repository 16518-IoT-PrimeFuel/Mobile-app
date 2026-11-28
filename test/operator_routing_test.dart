import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_app/app/app_router.dart';
import 'package:mobile_app/domain/auth/auth_repository.dart';
import 'package:mobile_app/domain/auth/auth_session.dart';
import 'package:mobile_app/domain/auth/sign_up_request.dart';
import 'package:mobile_app/features/auth/application/auth_providers.dart';
import 'package:mobile_app/features/operator/application/operator_providers.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';

import 'support/fake_operator_repository.dart';
import 'support/operator_harness.dart';

const _operator = ['ROLE_OPERATOR'];

void main() {
  _test('an operator session lands on its deliveries, not on Home', (
    tester,
  ) async {
    final repo = FakeOperatorRepository(
      deliveries: [fakeDelivery(1, DeliveryPhysicalState.assigned)],
    );
    final router = await _pump(tester, roles: _operator, repo: repo);
    expect(locationOf(router), '/operator/deliveries');
    expect(find.text('Mis entregas'), findsOneWidget);
    expect(
      find.text(
        'Vista previa con datos de ejemplo. Nada se envía al servidor.',
      ),
      findsNothing,
    );
  });

  _test('an operator is bounced from buyer and provider routes', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      roles: _operator,
      repo: FakeOperatorRepository(),
    );
    for (final path in ['/home', '/orders', '/dispatches', '/account']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/deliveries', reason: path);
    }
  });

  _test('an operator can open a delivery and notifications by link', (
    tester,
  ) async {
    final repo = FakeOperatorRepository(
      deliveries: [fakeDelivery(58, DeliveryPhysicalState.started)],
    );
    final router = await _pump(tester, roles: _operator, repo: repo);
    router.go('/operator/deliveries/58');
    await tester.pumpAndSettle();
    expect(find.text('Entrega #58'), findsOneWidget);
    router.go('/operator/notifications');
    await tester.pumpAndSettle();
    expect(find.text('Alertas'), findsWidgets);
  });

  _test('a buyer cannot open the operator screens', (tester) async {
    final router = await _pump(
      tester,
      roles: const ['ROLE_BUYER'],
      repo: FakeOperatorRepository(),
    );
    router.go('/operator/deliveries');
    await tester.pumpAndSettle();
    expect(locationOf(router), '/home');
  });

  _test('signed-out users are sent to login', (tester) async {
    final router = await _pump(tester, repo: FakeOperatorRepository());
    router.go('/operator/deliveries');
    await tester.pumpAndSettle();
    expect(locationOf(router), '/login');
  });

  _test('the operator signs out from the Cuenta tab', (tester) async {
    await _pump(tester, roles: _operator, repo: FakeOperatorRepository());
    await tester.tap(find.byKey(const ValueKey('tab-account')));
    await tester.pumpAndSettle();
    expect(find.text('ana@example.test'), findsOneWidget);
    expect(find.text('Operario'), findsOneWidget);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(locationOf(_container.read(appRouterProvider)), '/login');
  });

  group('guest preview with ?role=operator', () {
    _test('shows the labelled mock, cancelled delivery included', (
      tester,
    ) async {
      final router = await _pump(tester, guest: true);
      router.go('/home?role=operator');
      await tester.pumpAndSettle();
      expect(locationOf(router), '/operator/deliveries');
      expect(
        find.text(
          'Vista previa con datos de ejemplo. Nada se envía al servidor.',
        ),
        findsOneWidget,
      );
      expect(find.text('Asignada'), findsWidgets);
      await tester.scrollUntilVisible(find.text('Cancelada'), 200);
      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.byKey(const ValueKey('unread-badge')), findsOneWidget);
    });

    _test('/home without the query is still the requester home', (
      tester,
    ) async {
      final router = await _pump(tester, guest: true);
      router.go('/home');
      await tester.pumpAndSettle();
      expect(locationOf(router), '/home');
    });

    _test(
      'walks the whole flow on the mock and shows the DELIVERY_CANCELLED notice',
      (tester) async {
        final router = await _pump(tester, guest: true);
        router.go('/home?role=operator');
        await tester.pumpAndSettle();

        // Notifications: the cancelled one points at a read-only delivery.
        await tester.tap(find.byKey(const ValueKey('tab-alerts')));
        await tester.pumpAndSettle();
        expect(find.text('Entrega cancelada'), findsOneWidget);
        await tester.tap(find.text('Entrega cancelada'));
        await tester.pumpAndSettle();
        expect(
          find.text('Cancelada por el distribuidor. Solo lectura.'),
          findsOneWidget,
        );
        expect(find.text('Iniciar entrega'), findsNothing);
        router.go('/operator/deliveries');
        await tester.pumpAndSettle();

        // Delivery 101: start -> arrive -> complete.
        await tester.tap(find.text('Minera Andina SAC'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Iniciar entrega'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Llegué: checklist de seguridad'));
        await tester.pumpAndSettle();
        for (var i = 0; i < 7; i++) {
          await tester.ensureVisible(find.byKey(ValueKey('check-$i')));
          await tester.tap(find.byKey(ValueKey('check-$i')));
          await tester.pump();
        }
        await tester.tap(find.text('Confirmar e iniciar descarga'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Completar entrega'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('volume-field')),
          '790',
        );
        await tester.enterText(
          find.byKey(const ValueKey('receiver-field')),
          'Luis Rojas',
        );
        await tester.tap(find.text('Confirmar entrega'));
        await tester.pumpAndSettle();
        expect(find.text('Completada'), findsOneWidget);
        expect(find.text('Luis Rojas'), findsOneWidget);
      },
    );
  });
}

late ProviderContainer _container;

/// Like testWidgets, but releases the container (and its alerts timer) before
/// the framework checks for pending timers.
void _test(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      await tester.pumpWidget(const SizedBox());
      _container.dispose();
    }
  });
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  List<String>? roles,
  bool guest = false,
  FakeOperatorRepository? repo,
}) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(_Auth(roles ?? const [])),
      if (repo != null) operatorRepositoryProvider.overrideWithValue(repo),
    ],
  );
  final controller = container.read(authControllerProvider.notifier);
  if (guest) {
    controller.continueAsGuest();
  } else if (roles != null) {
    await controller.signIn(
      username: 'ana@example.test',
      password: 'Password1',
      rememberMe: false,
    );
  }
  _container = container;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      // Like FullTankApp: a new session builds a new router.
      child: Consumer(
        builder: (_, ref, __) =>
            MaterialApp.router(routerConfig: ref.watch(appRouterProvider)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container.read(appRouterProvider);
}

class _Auth implements AuthRepository {
  _Auth(this.roles);
  final List<String> roles;

  @override
  Future<AuthSession> signIn(
    String username,
    String password, {
    required bool rememberMe,
  }) async => AuthSession(username: username, token: 'token', roles: roles);

  @override
  Future<AuthSession?> restoreSession() async => null;

  @override
  Future<void> signUp(SignUpRequest request) async {}

  @override
  Future<void> requestPasswordReset(String email) async {}

  @override
  Future<void> resetPassword(String token, String newPassword) async {}

  @override
  Future<void> signOut() async {}
}
