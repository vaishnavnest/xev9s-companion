import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_status.dart';

void main() {
  group('VehicleStatus Model Tests', () {
    final completeJson = {
      'vehicle_id': 'veh_9S0001',
      'operating_state': 'PARKED',
      'connectivity_status': 'ONLINE',
      'battery_percentage': 64.0,
      'estimated_range_km': 312.5,
      'odometer_km': 12874.3,
      'speed_kph': 0.0,
      'is_locked': true,
      'cabin_preconditioning_active': false,
      'charging_status': 'NOT_CONNECTED',
      'charging_power_kw': null,
      'timestamp': '2026-11-18T04:30:00.000Z',
      'is_stale': false,
    };

    test('fromJson parses complete JSON accurately', () {
      final status = VehicleStatus.fromJson(completeJson);

      expect(status.vehicleId, 'veh_9S0001');
      expect(status.vehicleState, VehicleState.parked);
      expect(status.connectivity, ConnectivityStatus.online);
      expect(status.battery?.percent, 64.0);
      expect(status.range?.estimatedKm, 312.5);
      expect(status.odometerKm, 12874.3);
      expect(status.speedKmh, 0.0);
      expect(status.lockState, LockState.locked);
      expect(status.preconditioningState, PreconditioningState.inactive);
      expect(status.charging?.state, ChargingState.notConnected);
      expect(status.charging?.powerKw, isNull);
      expect(status.lastUpdatedAt, DateTime.parse('2026-11-18T04:30:00.000Z'));
      expect(status.isStale, isFalse);
      expect(status.isOffline, isFalse);
      expect(status.showStale, isFalse);
    });

    test('fromJson parses offline variant with null speed/power and is_stale=true', () {
      final offlineJson = {
        'vehicle_id': 'veh_9S0001',
        'operating_state': 'OFFLINE',
        'connectivity_status': 'OFFLINE',
        'battery_percentage': 42.0,
        'odometer_km': 12874.3,
        'speed_kph': null,
        'charging_status': 'NOT_CONNECTED',
        'charging_power_kw': null,
        'timestamp': '2026-11-18T02:00:00.000Z',
        'is_stale': true,
      };

      final status = VehicleStatus.fromJson(offlineJson);

      expect(status.vehicleState, VehicleState.offline);
      expect(status.connectivity, ConnectivityStatus.offline);
      expect(status.speedKmh, isNull);
      expect(status.charging?.powerKw, isNull);
      expect(status.isStale, isTrue);
      expect(status.isOffline, isTrue);
      expect(status.showStale, isTrue);
    });

    test('unknown enum values fallback to unknown without throwing', () {
      final unknownEnumsJson = {
        'vehicle_id': 'veh_9S0001',
        'operating_state': 'FLYING_FUTURE_STATE',
        'connectivity_status': 'SATELLITE_MESH',
        'charging_status': 'SUPER_CHARGING_LEVEL_9',
        'timestamp': '2026-11-18T04:30:00.000Z',
      };

      final status = VehicleStatus.fromJson(unknownEnumsJson);

      expect(status.vehicleState, VehicleState.unknown);
      expect(status.connectivity, ConnectivityStatus.unknown);
      expect(status.charging?.state, ChargingState.unknown);
    });

    test('missing required fields throw FormatException', () {
      expect(
        () => VehicleStatus.fromJson(Map.from(completeJson)..remove('vehicle_id')),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => VehicleStatus.fromJson(Map.from(completeJson)..remove('operating_state')),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => VehicleStatus.fromJson(Map.from(completeJson)..remove('timestamp')),
        throwsA(isA<FormatException>()),
      );
    });

    group('merge()', () {
      final initial = VehicleStatus.fromJson(completeJson);

      test('newer replaces older status', () {
        final newer = initial.copyWith(
          speedKmh: 45.0,
          vehicleState: VehicleState.driving,
          lastUpdatedAt: DateTime.parse('2026-11-18T04:31:00.000Z'),
        );

        final merged = initial.merge(newer);
        expect(merged.speedKmh, 45.0);
        expect(merged.vehicleState, VehicleState.driving);
        expect(merged.lastUpdatedAt, DateTime.parse('2026-11-18T04:31:00.000Z'));
      });

      test('older or out-of-date event is ignored', () {
        final older = initial.copyWith(
          speedKmh: 90.0,
          lastUpdatedAt: DateTime.parse('2026-11-18T04:20:00.000Z'),
        );

        final merged = initial.merge(older);
        expect(merged.speedKmh, 0.0);
        expect(merged.lastUpdatedAt, initial.lastUpdatedAt);
      });
    });

    group('effectiveBatteryLevel', () {
      test('derives unavailable when battery_percentage is null or missing', () {
        final statusNoBattery =
            VehicleStatus.fromJson(Map.from(completeJson)..remove('battery_percentage'));
        expect(statusNoBattery.effectiveBatteryLevel, BatteryLevel.unavailable);

        final statusNullPct = VehicleStatus.fromJson(
          Map.from(completeJson)..['battery_percentage'] = null,
        );
        expect(statusNullPct.effectiveBatteryLevel, BatteryLevel.unavailable);
      });

      test('derives warning when percent <= 20%', () {
        final status20 = VehicleStatus.fromJson(
          Map.from(completeJson)..['battery_percentage'] = 20.0,
        );
        expect(status20.effectiveBatteryLevel, BatteryLevel.warning);

        final status15 = VehicleStatus.fromJson(
          Map.from(completeJson)..['battery_percentage'] = 15.0,
        );
        expect(status15.effectiveBatteryLevel, BatteryLevel.warning);
      });

      test('derives normal when percent > 20%', () {
        final status21 = VehicleStatus.fromJson(
          Map.from(completeJson)..['battery_percentage'] = 21.0,
        );
        expect(status21.effectiveBatteryLevel, BatteryLevel.normal);

        final status80 = VehicleStatus.fromJson(
          Map.from(completeJson)..['battery_percentage'] = 80.0,
        );
        expect(status80.effectiveBatteryLevel, BatteryLevel.normal);
      });
    });

    group('snake_case connectivity_status & is_stale parsing', () {
      test('parses connectivity_status and is_stale from TelemetryResponse', () {
        final status = VehicleStatus.fromJson({
          'vehicle_id': 'veh_9S0001',
          'operating_state': 'parked',
          'connectivity_status': 'offline',
          'is_stale': true,
          'timestamp': '2026-11-18T10:30:00Z',
        });

        expect(status.connectivity, ConnectivityStatus.offline);
        expect(status.isOffline, isTrue);
        expect(status.isStale, isTrue);
      });

      test('defaults connectivity to unknown when operating_state lacks connectivity_status', () {
        final status = VehicleStatus.fromJson({
          'vehicle_id': 'veh_9S0001',
          'operating_state': 'parked',
          'timestamp': '2026-11-18T10:30:00Z',
        });

        expect(status.connectivity, ConnectivityStatus.unknown);
        expect(status.isStale, isFalse);
      });

      test('merge preserves known connectivity when incoming connectivity is unknown', () {
        final current = VehicleStatus.fromJson(completeJson);
        final incoming = VehicleStatus.fromJson({
          'vehicle_id': 'veh_9S0001',
          'operating_state': 'driving',
          'timestamp': '2026-11-18T10:35:00Z',
        });

        final merged = current.merge(incoming);
        expect(merged.connectivity, ConnectivityStatus.online);
        expect(merged.vehicleState, VehicleState.driving);
      });
    });
  });
}
