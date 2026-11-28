import '../domain/auth/auth_session.dart';
import '../features/home/presentation/home_page.dart';

const providerRole = 'ROLE_PROVIDER';
const buyerRole = 'ROLE_BUYER';
const operatorRole = 'ROLE_OPERATOR';
const operatorHome = '/operator/deliveries';

/// Buyer and provider screens an operator never sees.
const _appAreas = [
  '/home',
  '/inventory',
  '/orders',
  '/reports',
  '/account',
  '/dispatches',
  '/provider',
  '/support',
  '/notifications',
  '/customers',
];

/// Whether [session] is the offline preview session created by
/// `AuthController.continueAsGuest`.
bool isGuestSession(AuthSession? session) => session?.token == 'guest';

/// Home variant for [session]: `ROLE_PROVIDER` gets the provider home and
/// everything else the requester home.
///
/// Only the guest preview session may override the variant, through
/// [previewRole] (`?role=provider`), so every screen stays reviewable without
/// an account. Real sessions always follow their roles.
HomeRole homeRoleFor(AuthSession? session, {String? previewRole}) {
  if (isGuestSession(session)) {
    return previewRole == 'provider' ? HomeRole.provider : HomeRole.requester;
  }
  return session?.roles.contains(providerRole) ?? false
      ? HomeRole.provider
      : HomeRole.requester;
}

/// Mirrors the Angular `providerGuard` / `buyerGuard`: `/provider/**` and
/// `/dispatches/**` need `ROLE_PROVIDER`, `/orders/new` needs `ROLE_BUYER`,
/// `/operator/**` needs `ROLE_OPERATOR`. A signed-in user without the role
/// goes to `/home` (mobile has no access-denied page). An operator is the
/// other way round: every buyer/provider area sends them to [operatorHome].
/// Returns `null` when the route is allowed.
///
/// Decision: the guest preview session bypasses these guards, so every screen
/// can still be previewed offline as before; `/home?role=operator` ([previewRole])
/// opens the operator flow. Signed-out users are handled by
/// the authentication redirect, not here.
String? roleGuardRedirect(
  AuthSession? session,
  String location, {
  String? previewRole,
}) {
  if (session == null) return null;
  // The guest may preview the operator flow, nothing else is guarded for it.
  if (isGuestSession(session)) {
    return location == '/home' && previewRole == 'operator'
        ? operatorHome
        : null;
  }
  final roles = session.roles;
  final inOperatorArea = _isUnder(location, '/operator');
  if (roles.contains(operatorRole)) {
    return !inOperatorArea && _appAreas.any((a) => _isUnder(location, a))
        ? operatorHome
        : null;
  }
  if (inOperatorArea) return '/home';
  final providerOnly =
      _isUnder(location, '/provider') || _isUnder(location, '/dispatches');
  if (providerOnly && !roles.contains(providerRole)) return '/home';
  if (location == '/orders/new' && !roles.contains(buyerRole)) return '/home';
  return null;
}

bool _isUnder(String location, String base) =>
    location == base || location.startsWith('$base/');
