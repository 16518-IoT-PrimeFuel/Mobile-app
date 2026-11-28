import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/data/api_client.dart';
import 'package:mobile_app/data/fulltank_api.dart';
import 'package:mobile_app/features/operator/domain/operator_delivery.dart';

const _json = {
  'id': 58,
  'orderId': 91,
  'status': 'DISPATCHED',
  'physicalState': 'ASSIGNED',
  'driver': {'id': 8, 'firstName': 'Ana', 'lastName': 'Díaz'},
  'tanker': {'id': 12, 'licensePlate': 'ABC-123'},
  'scheduledDate': '2026-10-02',
  'windowStart': '2026-10-02T13:00:00Z',
  'windowEnd': '2026-10-02T15:00:00Z',
  'buyerCompanyId': 4,
  'buyerCompanyName': 'Comprador SAC',
  'customerAccountId': 7,
  'siteId': 10,
  'deliveryAddress': 'Planta Lima',
  'requestedVolume': 800.0,
  'unit': 'LITRE',
  'deliveredVolume': null,
  'receiverName': null,
};

void main() {
  group('OperatorDelivery.fromJson', () {
    test('maps every field of ProviderDeliveryResource', () {
      final d = OperatorDelivery.fromJson(_json);
      expect(d.id, 58);
      expect(d.orderId, 91);
      expect(d.state, DeliveryPhysicalState.assigned);
      expect(d.tankerPlate, 'ABC-123');
      expect(d.buyerCompanyName, 'Comprador SAC');
      expect(d.deliveryAddress, 'Planta Lima');
      expect(d.requestedVolume, 800.0);
      expect(d.unit, 'LITRE');
      expect(d.windowStart, DateTime.utc(2026, 10, 2, 13));
      expect(d.windowEnd, DateTime.utc(2026, 10, 2, 15));
      expect(d.deliveredVolume, isNull);
      expect(d.receiverName, isNull);
    });

    test('keeps nulls null instead of inventing values', () {
      final d = OperatorDelivery.fromJson({
        'id': 1,
        'orderId': 2,
        'physicalState': 'COMPLETED',
        'deliveredVolume': 780,
        'receiverName': 'María Quispe',
      });
      expect(d.windowStart, isNull);
      expect(d.tankerPlate, isNull);
      expect(d.buyerCompanyName, isNull);
      expect(d.requestedVolume, isNull);
      expect(d.deliveredVolume, 780.0);
      expect(d.receiverName, 'María Quispe');
    });

    test('CANCELLED is told apart from FAILED by physicalState only', () {
      final cancelled = OperatorDelivery.fromJson({
        ..._json,
        'status': 'FAILED',
        'physicalState': 'CANCELLED',
      });
      final failed = OperatorDelivery.fromJson({
        ..._json,
        'status': 'FAILED',
        'physicalState': 'FAILED',
      });
      expect(cancelled.state, DeliveryPhysicalState.cancelled);
      expect(failed.state, DeliveryPhysicalState.failed);
      expect(cancelled.isTerminal, isTrue);
      expect(failed.isTerminal, isTrue);
    });

    test('an unknown or missing state does not break parsing', () {
      expect(
        OperatorDelivery.fromJson({
          ..._json,
          'physicalState': 'TELEPORTED',
        }).state,
        DeliveryPhysicalState.unknown,
      );
      expect(
        OperatorDelivery.fromJson({..._json, 'physicalState': null}).state,
        DeliveryPhysicalState.unknown,
      );
    });

    test('only ASSIGNED, STARTED, ARRIVED and DELIVERING are actionable', () {
      bool open(String s) =>
          OperatorDelivery.fromJson({..._json, 'physicalState': s}).isOpen;
      expect(open('ASSIGNED'), isTrue);
      expect(open('STARTED'), isTrue);
      expect(open('ARRIVED'), isTrue);
      expect(open('DELIVERING'), isTrue);
      expect(open('COMPLETED'), isFalse);
      expect(open('FAILED'), isFalse);
      expect(open('CANCELLED'), isFalse);
      expect(open('SOMETHING_NEW'), isFalse);
    });
  });

  test(
    'operator routes and lifecycle actions use the backend contract',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <(String, String, String)>[];
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        seen.add((request.method, request.uri.path, body));
        request.response
          ..statusCode = HttpStatus.noContent
          ..close();
      });
      try {
        final api = FullTankApi(
          ApiClient(baseUrl: 'http://127.0.0.1:${server.port}/api'),
        );
        await api.operatorDeliveries();
        await api.operatorDelivery(58);
        await api.startDelivery(58);
        await api.arriveDelivery(58);
        await api.completeDelivery(
          58,
          deliveredVolume: 780,
          receiverName: 'María Quispe',
        );
        await api.failDelivery(58, 'Cliente ausente');
        expect(seen, [
          ('GET', '/api/operator/deliveries', ''),
          ('GET', '/api/operator/deliveries/58', ''),
          ('POST', '/api/deliveries/58/start', ''),
          ('POST', '/api/deliveries/58/arrive', ''),
          (
            'POST',
            '/api/deliveries/58/complete',
            '{"deliveredVolume":780.0,"receiverName":"María Quispe"}',
          ),
          ('POST', '/api/deliveries/58/fail', '{"reason":"Cliente ausente"}'),
        ]);
      } finally {
        await server.close(force: true);
      }
    },
  );
}
