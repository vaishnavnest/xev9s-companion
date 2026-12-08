import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/network/api_client.dart';
import 'package:xev9s_app/features/vehicles/data/vehicle_repository.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';

class FakeVehicleApiClient extends ApiClient {
  FakeVehicleApiClient({this.getHandler, this.postHandler})
      : super(baseUrl: 'http://test.local');

  final Future<dynamic> Function(String path, dynamic query)? getHandler;
  final Future<dynamic> Function(String path, dynamic body)? postHandler;

  @override
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    if (getHandler != null) {
      final res = await getHandler!(path, query);
      return parse(res);
    }
    return parse([]);
  }

  @override
  Future<T> post<T>(
    String path, {
    Object? body,
    Map<String, dynamic>? headers,
    required T Function(Object? json) parse,
  }) async {
    if (postHandler != null) {
      final res = await postHandler!(path, body);
      return parse(res);
    }
    return parse([]);
  }
}

void main() {
  group('VehicleRepository', () {
    test('listVehicles calls GET /vehicles and parses list', () async {
      final client = FakeVehicleApiClient(
        getHandler: (path, _) async {
          expect(path, equals('/vehicles'));
          return {
            'vehicles': [
              {
                'vehicle_id': 'veh_9S0001',
                'model': 'XEV 9S Performance',
                'association_status': 'ASSOCIATED',
                'connectivity_status': 'ONLINE',
              },
            ],
          };
        },
      );

      final repo = ApiVehicleRepository(apiClient: client);
      final vehicles = await repo.listVehicles();

      expect(vehicles.length, equals(1));
      expect(vehicles.first.vehicleId, equals('veh_9S0001'));
      expect(vehicles.first.associationStatus, equals(AssociationStatus.associated));
    });

    test('associateVehicle trims inputs and returns updated list', () async {
      final client = FakeVehicleApiClient(
        postHandler: (path, body) async {
          expect(path, equals('/vehicles/associate'));
          expect(body['vehicle_id'], equals('XEV9S-2026-0002'));
          expect(body['pairing_code'], equals('123456'));

          return {
            'vehicles': [
              {
                'vehicle_id': 'veh_9S0001',
                'model': 'Model 1',
                'association_status': 'ASSOCIATED',
              },
              {
                'vehicle_id': 'veh_9S0002',
                'model': 'Model 2',
                'association_status': 'ASSOCIATED',
              },
            ],
          };
        },
      );

      final repo = ApiVehicleRepository(apiClient: client);
      final vehicles = await repo.associateVehicle(
        identifier: '  XEV9S-2026-0002  ',
        pairingCode: '  123456  ',
      );

      expect(vehicles.length, equals(2));
      expect(vehicles.last.vehicleId, equals('veh_9S0002'));
      expect(vehicles.last.model, equals('Model 2'));
    });
  });
}
