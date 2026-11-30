import 'package:flutter_test/flutter_test.dart';
import 'package:xev9s_app/core/utils/validators.dart';

void main() {
  final fixedNow = DateTime(2026, 11, 30, 10, 0);

  group('Validators.dateRange', () {
    test('returns null for a valid range within 366 days', () {
      expect(
        Validators.dateRange(
          DateTime(2026, 11, 1),
          DateTime(2026, 11, 30),
          now: fixedNow,
        ),
        isNull,
      );
    });

    test('returns null for single-day range on today', () {
      expect(
        Validators.dateRange(
          DateTime(2026, 11, 30),
          DateTime(2026, 11, 30),
          now: fixedNow,
        ),
        isNull,
      );
    });

    test('returns error when from or to is null', () {
      expect(
        Validators.dateRange(null, DateTime(2026, 11, 30), now: fixedNow),
        isNotNull,
      );
      expect(
        Validators.dateRange(DateTime(2026, 11, 1), null, now: fixedNow),
        isNotNull,
      );
    });

    test('returns error when from is after to', () {
      expect(
        Validators.dateRange(
          DateTime(2026, 11, 20),
          DateTime(2026, 11, 10),
          now: fixedNow,
        ),
        'Start date must be on or before end date.',
      );
    });

    test('returns error when to is in the future', () {
      expect(
        Validators.dateRange(
          DateTime(2026, 11, 25),
          DateTime(2026, 12, 1),
          now: fixedNow,
        ),
        'End date cannot be in the future.',
      );
    });

    test('returns error when span exceeds 366 days', () {
      expect(
        Validators.dateRange(
          DateTime(2025, 11, 28),
          DateTime(2026, 11, 30),
          now: fixedNow,
        ),
        'Date range cannot exceed 366 days.',
      );
    });
  });
}
