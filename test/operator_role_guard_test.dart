import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/app/role_routing.dart';
import 'package:mobile_app/domain/auth/auth_session.dart';

const _operator = AuthSession(
  username: 'ana',
  token: 't',
  roles: ['ROLE_OPERATOR'],
);
const _buyer = AuthSession(username: 'b', token: 't', roles: ['ROLE_BUYER']);
const _provider = AuthSession(
  username: 'p',
  token: 't',
  roles: ['ROLE_PROVIDER'],
);
const _guest = AuthSession(username: 'Invitado', token: 'guest');

const _buyerAndProviderAreas = [
  '/home',
  '/home/provider',
  '/orders',
  '/orders/new',
  '/inventory',
  '/reports/sales',
  '/account',
  '/dispatches',
  '/provider/orders',
  '/customers',
  '/notifications',
  '/support/help',
];

const _operatorAreas = [
  '/operator/deliveries',
  '/operator/deliveries/58',
  '/operator/notifications',
];

void main() {
  test('the operator role and home are the backend ones', () {
    expect(operatorRole, 'ROLE_OPERATOR');
    expect(operatorHome, '/operator/deliveries');
  });

  test('an operator is kept out of buyer and provider screens', () {
    for (final path in _buyerAndProviderAreas) {
      expect(roleGuardRedirect(_operator, path), operatorHome, reason: path);
    }
  });

  test('an operator keeps the operator screens and the reset link', () {
    for (final path in [..._operatorAreas, '/reset-password']) {
      expect(roleGuardRedirect(_operator, path), isNull, reason: path);
    }
  });

  test('buyers and providers cannot open the operator screens', () {
    for (final session in [_buyer, _provider]) {
      for (final path in _operatorAreas) {
        expect(roleGuardRedirect(session, path), '/home', reason: path);
      }
    }
    expect(
      roleGuardRedirect(
        const AuthSession(username: 'x', token: 't', roles: []),
        '/operator/deliveries',
      ),
      '/home',
    );
  });

  test('existing buyer and provider guards are unchanged', () {
    expect(roleGuardRedirect(_buyer, '/dispatches'), '/home');
    expect(roleGuardRedirect(_provider, '/orders/new'), '/home');
    expect(roleGuardRedirect(_buyer, '/orders/new'), isNull);
  });

  test('a guest may preview the operator flow only on /home?role=operator', () {
    expect(
      roleGuardRedirect(_guest, '/home', previewRole: 'operator'),
      operatorHome,
    );
    expect(roleGuardRedirect(_guest, '/home'), isNull);
    expect(roleGuardRedirect(_guest, '/home', previewRole: 'provider'), isNull);
    for (final path in _operatorAreas) {
      expect(roleGuardRedirect(_guest, path), isNull, reason: path);
    }
  });

  test('a real session cannot force the operator preview with a query', () {
    expect(roleGuardRedirect(_buyer, '/home', previewRole: 'operator'), isNull);
    expect(roleGuardRedirect(null, '/home', previewRole: 'operator'), isNull);
  });
}
