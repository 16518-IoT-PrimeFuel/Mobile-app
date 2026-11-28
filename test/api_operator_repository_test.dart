import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/data/api_client.dart';
import 'package:mobile_app/data/fulltank_api.dart';
import 'package:mobile_app/features/operator/data/api_operator_repository.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';
import 'package:mobile_app/features/operator/domain/operator_repository.dart';

Map<String, dynamic> _row(int id, String state) => {
  'id': id,
  'orderId': id + 100,
  'physicalState': state,
  'buyerCompanyName': 'Comprador SAC',
};

void main() {
  test('list keeps the order given by the backend', () async {
    final api = _Api(list: [_row(3, 'ASSIGNED'), _row(1, 'CANCELLED')]);
    final items = await ApiOperatorRepository(api).deliveries();
    expect(items.map((d) => d.id), [3, 1]);
    expect(items.last.state, DeliveryPhysicalState.cancelled);
  });

  test('an empty list is an empty list', () async {
    expect(await ApiOperatorRepository(_Api(list: [])).deliveries(), isEmpty);
  });

  test('a non-list response is rejected, not shown as empty', () {
    expect(
      ApiOperatorRepository(_Api(list: {'x': 1})).deliveries(),
      throwsA(isA<FormatException>()),
    );
  });

  test('detail maps the delivery', () async {
    final d = await ApiOperatorRepository(
      _Api(one: _row(7, 'STARTED')),
    ).delivery(7);
    expect(d.id, 7);
    expect(d.state, DeliveryPhysicalState.started);
  });

  test('actions hit the matching API call with the delivery id', () async {
    final api = _Api();
    final repo = ApiOperatorRepository(api);
    await repo.start(5);
    await repo.arrive(5);
    await repo.complete(
      5,
      deliveredVolume: 780,
      receiverName: '  María Quispe ',
    );
    await repo.fail(5, ' Cliente ausente ');
    expect(api.calls, [
      'start:5',
      'arrive:5',
      'complete:5:780.0:María Quispe',
      'fail:5:Cliente ausente',
    ]);
  });

  test(
    'complete validates receiver and volume before calling the API',
    () async {
      final api = _Api();
      final repo = ApiOperatorRepository(api);
      for (final bad in <(double, String)>[
        (780, ''),
        (780, '   '),
        (780, 'x' * 121),
        (0, 'María'),
        (-5, 'María'),
      ]) {
        await expectLater(
          repo.complete(5, deliveredVolume: bad.$1, receiverName: bad.$2),
          throwsA(_kind(OperatorFailureKind.invalid)),
          reason: '$bad',
        );
      }
      expect(api.calls, isEmpty);
    },
  );

  test('the receiver needs 3 to 120 characters once trimmed', () async {
    for (final name in ['', ' ', 'ab', '  ab  ', 'x' * 121]) {
      final api = _Api();
      await expectLater(
        ApiOperatorRepository(
          api,
        ).complete(5, deliveredVolume: 1, receiverName: name),
        throwsA(_kind(OperatorFailureKind.invalid)),
        reason: '"$name"',
      );
      expect(api.calls, isEmpty);
    }
    final api = _Api();
    await ApiOperatorRepository(
      api,
    ).complete(5, deliveredVolume: 1, receiverName: ' abc ');
    expect(api.calls, ['complete:5:1.0:abc']);
  });

  test('a volume that is not a finite positive number is refused', () async {
    for (final volume in [double.nan, double.infinity, -1.0, 0.0]) {
      final api = _Api();
      await expectLater(
        ApiOperatorRepository(
          api,
        ).complete(5, deliveredVolume: volume, receiverName: 'Ana'),
        throwsA(_kind(OperatorFailureKind.invalid)),
        reason: '$volume',
      );
      expect(api.calls, isEmpty);
    }
  });

  test('a 120-character receiver name is accepted', () async {
    final api = _Api();
    await ApiOperatorRepository(
      api,
    ).complete(5, deliveredVolume: 1, receiverName: 'x' * 120);
    expect(api.calls, hasLength(1));
  });

  test('fail needs a reason', () async {
    final api = _Api();
    await expectLater(
      ApiOperatorRepository(api).fail(5, '  '),
      throwsA(_kind(OperatorFailureKind.invalid)),
    );
    expect(api.calls, isEmpty);
  });

  group('status codes become typed failures', () {
    final cases = <int, OperatorFailureKind>{
      404: OperatorFailureKind.changed,
      409: OperatorFailureKind.changed,
      400: OperatorFailureKind.invalid,
      422: OperatorFailureKind.volumeUnresolved,
      403: OperatorFailureKind.forbidden,
      500: OperatorFailureKind.unavailable,
    };
    cases.forEach((status, kind) {
      test('$status -> $kind on every call', () async {
        final repo = ApiOperatorRepository(_Api(status: status));
        for (final call in <Future<Object?> Function()>[
          repo.deliveries,
          () => repo.delivery(1),
          () => repo.start(1),
          () => repo.arrive(1),
          () => repo.complete(1, deliveredVolume: 1, receiverName: 'Ana'),
          () => repo.fail(1, 'x'),
        ]) {
          await expectLater(call(), throwsA(_kind(kind)));
        }
      });
    });

    test('a socket error is a network failure', () async {
      final repo = ApiOperatorRepository(_Api(socket: true));
      await expectLater(
        repo.start(1),
        throwsA(_kind(OperatorFailureKind.network)),
      );
    });
  });
}

Matcher _kind(OperatorFailureKind kind) =>
    isA<OperatorFailure>().having((e) => e.kind, 'kind', kind);

class _Api extends FullTankApi {
  _Api({this.list, this.one, this.status, this.socket = false})
    : super(ApiClient());
  final Object? list;
  final Object? one;
  final int? status;
  final bool socket;
  final calls = <String>[];

  Future<T> _go<T>(T Function() ok) async {
    if (socket) throw const SocketException('offline');
    if (status != null) throw ApiException(status!, '');
    return ok();
  }

  @override
  Future<dynamic> operatorDeliveries() => _go(() => list);
  @override
  Future<dynamic> operatorDelivery(int id) => _go(() => one);
  @override
  Future<dynamic> startDelivery(int id) => _go(() => calls.add('start:$id'));
  @override
  Future<dynamic> arriveDelivery(int id) => _go(() => calls.add('arrive:$id'));
  @override
  Future<dynamic> completeDelivery(
    int id, {
    double? deliveredVolume,
    String? receiverName,
  }) => _go(() => calls.add('complete:$id:$deliveredVolume:$receiverName'));
  @override
  Future<dynamic> failDelivery(int id, String reason) =>
      _go(() => calls.add('fail:$id:$reason'));
}
