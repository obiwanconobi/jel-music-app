import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';

void main() {
  final now = DateTime(2026, 12, 24, 15, 30);

  group('formatStatsDuration', () {
    test('formats seconds under a minute', () {
      expect(formatStatsDuration(0), '0s');
      expect(formatStatsDuration(45), '45s');
    });

    test('formats whole minutes', () {
      expect(formatStatsDuration(60), '1m');
    });

    test('formats whole hours', () {
      expect(formatStatsDuration(3600), '1h');
    });

    test('formats hours and minutes', () {
      expect(formatStatsDuration(5400), '1h 30m');
    });
  });

  group('formatClockDuration', () {
    test('formats zero', () {
      expect(formatClockDuration(0), '00:00');
    });

    test('pads minutes and seconds', () {
      expect(formatClockDuration(65), '01:05');
    });

    test('keeps minutes beyond an hour as total minutes', () {
      expect(formatClockDuration(3661), '61:01');
      expect(formatClockDuration(3665), '61:05');
    });
  });

  group('formatStatsPercent', () {
    test('rounds to the nearest whole percent', () {
      expect(formatStatsPercent(12.6), '13%');
      expect(formatStatsPercent(12.4), '12%');
      expect(formatStatsPercent(0), '0%');
    });
  });

  group('formatStatsRangeLabel', () {
    setUp(() {
      Intl.defaultLocale = 'en_US';
    });

    tearDown(() {
      Intl.defaultLocale = null;
    });

    test('today shows a single date', () {
      final window = statsRangeWindow(StatsRange.today, now: now);

      expect(formatStatsRangeLabel(StatsRange.today, window), 'Dec 24, 2026');
    });

    test('today label stays on the calendar date across DST transitions', () {
      final fallBack = statsRangeWindow(
        StatsRange.today,
        now: DateTime(2026, 11, 1, 15, 30),
      );
      final springForward = statsRangeWindow(
        StatsRange.today,
        now: DateTime(2026, 3, 8, 15, 30),
      );

      expect(formatStatsRangeLabel(StatsRange.today, fallBack), 'Nov 1, 2026');
      expect(
        formatStatsRangeLabel(StatsRange.today, springForward),
        'Mar 8, 2026',
      );
    });

    test('same-year multi-day window shows both dates', () {
      final window = statsRangeWindow(StatsRange.week, now: now);

      expect(
        formatStatsRangeLabel(StatsRange.week, window),
        'Dec 18 – Dec 24, 2026',
      );
    });

    test('cross-year multi-day window includes both years', () {
      final window = statsRangeWindow(StatsRange.year, now: now);

      expect(
        formatStatsRangeLabel(StatsRange.year, window),
        'Dec 25, 2025 – Dec 24, 2026',
      );
    });

    test('all shows All time', () {
      final window = statsRangeWindow(StatsRange.all, now: now);

      expect(formatStatsRangeLabel(StatsRange.all, window), 'All time');
    });
  });
}
