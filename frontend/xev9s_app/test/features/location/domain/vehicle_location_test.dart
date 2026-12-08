import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/location/domain/vehicle_location.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';

void main() {
  group('VehicleLocation Domain Tests', () {
    test('VehicleLocation.fromJson parses complete payload correctly', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'description': 'MG Road, Bengaluru',
        'operating_state': 'DRIVING',
        'timestamp': '2026-11-23T09:30:00Z',
        'is_current': true,
      };

      final location = VehicleLocation.fromJson(json);

      expect(location.vehicleId, 'veh_9S0001');
      expect(location.latitude, 12.9716);
      expect(location.longitude, 77.5946);
      expect(location.description, 'MG Road, Bengaluru');
      expect(location.vehicleState, VehicleState.driving);
      expect(location.reportedAt, DateTime.parse('2026-11-23T09:30:00Z'));
      expect(location.isCurrent, isTrue);
      expect(location.hasCoordinates, isTrue);
    });

    test('VehicleLocation.fromJson handles null coordinates properly', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'latitude': null,
        'longitude': null,
        'description': null,
        'operating_state': 'PARKED',
        'timestamp': null,
        'is_current': false,
      };

      final location = VehicleLocation.fromJson(json);

      expect(location.latitude, isNull);
      expect(location.longitude, isNull);
      expect(location.hasCoordinates, isFalse);
      expect(location.description, isNull);
      expect(location.reportedAt, isNull);
      expect(location.isCurrent, isFalse);
    });

    test('Null is never turned into 0.0 coordinates', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'latitude': null,
        'longitude': null,
        'operating_state': 'PARKED',
        'is_current': false,
      };

      final location = VehicleLocation.fromJson(json);

      expect(location.latitude, isNull);
      expect(location.longitude, isNull);
      expect(location.latitude, isNot(0.0));
      expect(location.longitude, isNot(0.0));
      expect(location.hasCoordinates, isFalse);
    });

    test('Explicit 0.0, 0.0 sent as numbers is treated as valid coordinates', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'latitude': 0.0,
        'longitude': 0.0,
        'description': 'Null Island',
        'operating_state': 'PARKED',
        'is_current': true,
      };

      final location = VehicleLocation.fromJson(json);

      expect(location.latitude, 0.0);
      expect(location.longitude, 0.0);
      expect(location.hasCoordinates, isTrue);
    });

    test('Out-of-range coordinates count as NO coordinates and do not crash', () {
      // Latitude > 90
      final loc1 = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 91.5,
        'longitude': 77.0,
        'is_current': true,
      });
      expect(loc1.hasCoordinates, isFalse);

      // Latitude < -90
      final loc2 = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': -95.0,
        'longitude': 77.0,
        'is_current': true,
      });
      expect(loc2.hasCoordinates, isFalse);

      // Longitude > 180
      final loc3 = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.0,
        'longitude': 185.0,
        'is_current': true,
      });
      expect(loc3.hasCoordinates, isFalse);

      // Longitude < -180
      final loc4 = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.0,
        'longitude': -185.0,
        'is_current': true,
      });
      expect(loc4.hasCoordinates, isFalse);

      // One coordinate null while other valid
      final loc5 = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.0,
        'longitude': null,
        'is_current': true,
      });
      expect(loc5.hasCoordinates, isFalse);
    });

    test('Unknown vehicleState string parses tolerantly to VehicleState.unknown', () {
      final json = {
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'operating_state': 'HOVERING',
        'is_current': true,
      };

      final location = VehicleLocation.fromJson(json);
      expect(location.vehicleState, VehicleState.unknown);
    });

    test('parses operating_state and falls back to offline when connectivity_status is offline', () {
      final driving = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'operating_state': 'DRIVING',
        'connectivity_status': 'online',
        'is_current': true,
      });
      expect(driving.vehicleState, VehicleState.driving);

      final offline = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'operating_state': null,
        'connectivity_status': 'offline',
        'is_current': false,
      });
      expect(offline.vehicleState, VehicleState.offline);

      final onlineNullState = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'operating_state': null,
        'connectivity_status': 'online',
        'is_current': true,
      });
      expect(onlineNullState.vehicleState, VehicleState.unknown);
    });

    test('Missing required vehicleId throws FormatException', () {
      expect(
        () => VehicleLocation.fromJson({
          'latitude': 12.9716,
          'longitude': 77.5946,
          'isCurrent': true,
        }),
        throwsFormatException,
      );

      expect(
        () => VehicleLocation.fromJson({
          'vehicleId': '',
          'latitude': 12.9716,
          'longitude': 77.5946,
        }),
        throwsFormatException,
      );
    });

    test('copyWith and toJson work as expected', () {
      final loc = const VehicleLocation(
        vehicleId: 'veh_1',
        latitude: 10.0,
        longitude: 20.0,
        isCurrent: true,
      );

      final updated = loc.copyWith(isCurrent: false, description: 'Updated');
      expect(updated.isCurrent, isFalse);
      expect(updated.description, 'Updated');
      expect(updated.latitude, 10.0);
      expect(updated.vehicleId, 'veh_1');

      final json = updated.toJson();
      expect(json['vehicle_id'], 'veh_1');
      expect(json['is_current'], isFalse);
      expect(json['description'], 'Updated');
    });

    test('Equality and props comparison', () {
      final loc1 = const VehicleLocation(
        vehicleId: 'veh_1',
        latitude: 10.0,
        longitude: 20.0,
        isCurrent: true,
      );
      final loc2 = const VehicleLocation(
        vehicleId: 'veh_1',
        latitude: 10.0,
        longitude: 20.0,
        isCurrent: true,
      );
      final loc3 = const VehicleLocation(
        vehicleId: 'veh_2',
        latitude: 10.0,
        longitude: 20.0,
        isCurrent: true,
      );

      expect(loc1, equals(loc2));
      expect(loc1, isNot(equals(loc3)));
    });

    test('infers isCurrent from non-null received_at when isCurrent/is_current are absent', () {
      final withReceivedAt = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'received_at': '2026-11-23T09:30:00Z',
      });
      expect(withReceivedAt.isCurrent, isTrue);

      final withNullReceivedAt = VehicleLocation.fromJson({
        'vehicle_id': 'veh_9S0001',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'received_at': null,
      });
      expect(withNullReceivedAt.isCurrent, isFalse);
    });
  });
}
