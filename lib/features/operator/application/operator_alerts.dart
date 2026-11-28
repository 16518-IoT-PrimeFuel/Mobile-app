import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../gaps/data/notification_repository.dart';
import 'operator_providers.dart';

/// Unread alerts of the operator plus a pending in-app notice.
class OperatorAlerts {
  const OperatorAlerts({this.unread = const [], this.notice});

  final List<NotificationItem> unread;

  /// A `DELIVERY_ASSIGNED` that arrived while the app was open and has not been
  /// shown yet.
  final NotificationItem? notice;

  int get count => unread.length;
}

/// Polls `GET /api/me/notifications/unread` (no push channel exists) every
/// [interval] while it is alive, i.e. while an operator screen is on screen.
///
/// shortcut: a Dart timer does not tick while the OS suspends the app, so
/// alerts that arrive in the background show up on the next tick after resume;
/// upgrade to push notifications if that delay matters.
class OperatorAlertsController extends StateNotifier<OperatorAlerts> {
  OperatorAlertsController(this._ref, Duration interval)
    : super(const OperatorAlerts()) {
    poll();
    _timer = Timer.periodic(interval, (_) => poll());
  }

  final Ref _ref;
  late final Timer _timer;
  final _seen = <int>{};
  bool _baseline = false;

  Future<void> poll() async {
    try {
      final unread = await _ref
          .read(operatorRepositoryProvider)
          .unreadNotifications();
      if (!mounted) return;
      final fresh = [
        for (final n in unread)
          if (_seen.add(n.id) && n.type == NotificationType.deliveryAssigned) n,
      ];
      // What was already unread when the area opened is not "arriving".
      final announce = _baseline && fresh.isNotEmpty;
      _baseline = true;
      state = OperatorAlerts(
        unread: unread,
        notice: announce ? fresh.last : state.notice,
      );
      if (announce) _ref.invalidate(operatorDeliveriesProvider);
    } catch (_) {
      // Keep the last known alerts; the next tick retries.
    }
  }

  void dismissNotice() {
    if (state.notice != null) state = OperatorAlerts(unread: state.unread);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}

final operatorAlertsProvider =
    StateNotifierProvider<OperatorAlertsController, OperatorAlerts>(
      (ref) => OperatorAlertsController(
        ref,
        ref.watch(operatorPollIntervalProvider),
      ),
    );
