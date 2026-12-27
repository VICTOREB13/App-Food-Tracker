import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/utils/streak_calculator.dart';

String _isoDate(DateTime date) {
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '${date.year}-$m-$d';
}

void main() {
  group('StreakCalculator', () {
    test('returns 0 for empty list or stale dates', () {
      final now = DateTime.now();
      final twoDaysAgo = DateTime(now.year, now.month, now.day - 2);

      expect(StreakCalculator.calculateStreakFromDates(const []), equals(0));
      expect(StreakCalculator.calculateStreakFromDates([_isoDate(twoDaysAgo)]), equals(0));
    });

    test('counts consecutive calendar days ending today and ignores duplicates', () {
      final now = DateTime.now();
      final dates = [
        _isoDate(now),
        _isoDate(now),
        _isoDate(DateTime(now.year, now.month, now.day - 1)),
        _isoDate(DateTime(now.year, now.month, now.day - 2)),
        _isoDate(DateTime(now.year, now.month, now.day - 3)),
        _isoDate(DateTime(now.year, now.month, now.day - 4)),
        _isoDate(DateTime(now.year, now.month, now.day - 6)),
      ];

      expect(StreakCalculator.calculateStreakFromDates(dates), equals(5));
    });

    test('keeps streak alive when most recent entry is yesterday', () {
      final now = DateTime.now();
      final dates = [
        _isoDate(DateTime(now.year, now.month, now.day - 1)),
        _isoDate(DateTime(now.year, now.month, now.day - 2)),
        _isoDate(DateTime(now.year, now.month, now.day - 3)),
      ];

      expect(StreakCalculator.calculateStreakFromDates(dates), equals(3));
    });
  });
}
