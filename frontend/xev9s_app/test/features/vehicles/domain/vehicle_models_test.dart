import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_connectivity.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';

void main() {
  group('AssociationStatus', () {
    test('fromString safely maps known and unknown values', () {
      expect(AssociationStatus.fromString('ASSOCIATED'), equals(AssociationStatus.associated));
      expect(AssociationStatus.fromString('associated'), equals(AssociationStatus.associated));
      expect(AssociationStatus.fromString('PENDING'), equals(AssociationStatus.pending));
      expect(AssociationStatus.fromString(null), equals(AssociationStatus.unknown));
      expect(AssociationStatus.fromString(''), equals(AssociationStatus.unknown));
      expect(AssociationStatus.fromString('FUTURE_STATUS'), equals(AssociationStatus.unknown));
    });
  });

  group('VehicleConnectivity', () {
    test('fromString safely maps known and unknown values', () {
      expect(VehicleConnectivity.fromString('ONLINE'), equals(VehicleConnectivity.online));
      expect(VehicleConnectivity.fromString('offline'), equals(VehicleConnectivity.offline));
      expect(VehicleConnectivity.fromString(null), equals(VehicleConnectivity.unknown));
      expect(VehicleConnectivity.fromString(''), equals(VehicleConnectivity.unknown));
      expect(VehicleConnectivity.fromString('5G_STANDBY'), equals(VehicleConnectivity.unknown));
    });
  });

  group('VehicleSummary', () {
    test('fromJson parses complete valid JSON with connectivity', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'model': 'XEV 9S Performance AWD',
        'association_status': 'ASSOCIATED',
        'connectivity_status': 'ONLINE',
      };

      final vehicle = VehicleSummary.fromJson(json);

      expect(vehicle.vehicleId, equals('veh_9S0001'));
      expect(vehicle.displayName, equals('XEV 9S Performance AWD'));
      expect(vehicle.model, equals('XEV 9S Performance AWD'));
      expect(vehicle.identifier, equals('veh_9S0001'));
      expect(vehicle.associationStatus, equals(AssociationStatus.associated));
      expect(vehicle.connectivity, equals(VehicleConnectivity.online));
      expect(vehicle.isAssociated, isTrue);
      expect(vehicle.isPending, isFalse);
      expect(vehicle.isOnline, isTrue);
      expect(vehicle.isOffline, isFalse);
      expect(vehicle.toJson(), equals(json));
    });

    test('displayName returns model', () {
      const vehicle = VehicleSummary(
        vehicleId: 'v1',
        model: 'XEV 9S Alpha',
        identifier: 'ID1',
        associationStatus: AssociationStatus.associated,
      );
      expect(vehicle.displayName, equals('XEV 9S Alpha'));
    });

    test('fromJson handles optional connectivity field when absent', () {
      final json = {
        'vehicle_id': 'veh_9S0002',
        'model': 'XEV 9S Base',
        'association_status': 'PENDING',
      };

      final vehicle = VehicleSummary.fromJson(json);

      expect(vehicle.vehicleId, equals('veh_9S0002'));
      expect(vehicle.connectivity, isNull);
      expect(vehicle.isPending, isTrue);
      expect(vehicle.isAssociated, isFalse);
    });

    test('fromJson throws FormatException on missing required fields', () {
      expect(
        () => VehicleSummary.fromJson({
          'model': 'Model',
          'association_status': 'ASSOCIATED',
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => VehicleSummary.fromJson({
          'vehicle_id': 'v1',
          'association_status': 'ASSOCIATED',
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => VehicleSummary.fromJson({
          'vehicle_id': 'v1',
          'model': 'Model',
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('fromJson parses snake_case connectivity_status', () {
      final vehicle = VehicleSummary.fromJson({
        'vehicle_id': 'veh_9S0003',
        'model': 'XEV 9S AWD',
        'association_status': 'associated',
        'connectivity_status': 'offline',
      });

      expect(vehicle.connectivity, VehicleConnectivity.offline);
      expect(vehicle.isOffline, isTrue);
    });
  });
}
