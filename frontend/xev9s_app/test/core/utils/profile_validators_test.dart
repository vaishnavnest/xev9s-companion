import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/constants/app_constants.dart';
import 'package:xev9s_app/core/utils/validators.dart';

void main() {
  group('Validators.profileName', () {
    test('rejects null, empty, and whitespace', () {
      expect(Validators.profileName(null), isNotNull);
      expect(Validators.profileName(''), isNotNull);
      expect(Validators.profileName('   '), isNotNull);
    });

    test('enforces maxNameLength after trimming', () {
      final exact = 'a' * AppConstants.maxNameLength;
      final padded = '  $exact  ';
      final tooLong = 'a' * (AppConstants.maxNameLength + 1);

      expect(Validators.profileName(exact), isNull);
      expect(Validators.profileName(padded), isNull);
      expect(Validators.profileName(tooLong), isNotNull);
    });
  });

  group('Validators.lowBatteryThreshold', () {
    test('enforces 5..50 inclusive', () {
      expect(Validators.lowBatteryThreshold(null), isNotNull);
      expect(Validators.lowBatteryThreshold(4), isNotNull);
      expect(Validators.lowBatteryThreshold(5), isNull);
      expect(Validators.lowBatteryThreshold(20), isNull);
      expect(Validators.lowBatteryThreshold(50), isNull);
      expect(Validators.lowBatteryThreshold(51), isNotNull);
    });
  });
}
