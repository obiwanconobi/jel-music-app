import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/models/stats.dart';

void main() {
  List<StatsArtistRow> artistsWithSeconds(List<int> seconds) => [
    for (var i = 0; i < seconds.length; i++)
      StatsArtistRow(
        artistId: 'a$i',
        artistName: 'Artist $i',
        plays: i + 1,
        totalSeconds: seconds[i],
      ),
  ];

  StatsSongRow songRow(String id, {int plays = 0, int totalSeconds = 0}) =>
      StatsSongRow(
        songId: id,
        title: 'Song $id',
        artist: 'Artist',
        plays: plays,
        totalSeconds: totalSeconds,
      );

  group('buildArtistSlices', () {
    test('8 artists produce top 5 plus one Others summing remaining once', () {
      final artists = artistsWithSeconds([500, 800, 300, 700, 400, 600, 200, 100]);

      final slices = buildArtistSlices(artists);

      expect(slices, hasLength(6));
      expect(
        slices.map((s) => s.label).toList(),
        [
          'Artist 1',
          'Artist 3',
          'Artist 5',
          'Artist 0',
          'Artist 4',
          'Others',
        ],
      );
      expect(slices.take(5).every((s) => !s.isOther), isTrue);
      expect(slices.take(5).every((s) => s.artist != null), isTrue);
      expect(slices[0].artist, same(artists[1]));

      final others = slices.last;
      expect(others.isOther, isTrue);
      expect(others.artist, isNull);
      expect(others.totalSeconds, 600);
      expect(others.percent, closeTo(600 / 3600 * 100, 1e-9));
      expect(
        slices.fold<int>(0, (sum, s) => sum + s.totalSeconds),
        3600,
      );
      expect(slices[0].percent, closeTo(800 / 3600 * 100, 1e-9));
    });

    test('stable order keeps input order on ties and does not double count', () {
      final tied = artistsWithSeconds([100, 100, 100]);

      final slices = buildArtistSlices(tied, topCount: 2);

      expect(slices, hasLength(3));
      expect(slices[0].label, 'Artist 0');
      expect(slices[1].label, 'Artist 1');
      expect(slices[2].label, 'Others');
      expect(slices[2].totalSeconds, 100);
    });

    test('fewer than or equal to topCount returns all artists without Others', () {
      final artists = artistsWithSeconds([100, 50, 25]);

      final slices = buildArtistSlices(artists);

      expect(slices, hasLength(3));
      expect(slices.every((s) => !s.isOther), isTrue);
      expect(slices.map((s) => s.label), ['Artist 0', 'Artist 1', 'Artist 2']);
      expect(slices[0].totalSeconds, 100);
      expect(slices[0].percent, closeTo(100 / 175 * 100, 1e-9));
    });

    test('empty artists or zero total returns empty', () {
      expect(buildArtistSlices(const []), isEmpty);
      expect(
        buildArtistSlices(
          artistsWithSeconds([0, 0, 0]),
        ),
        isEmpty,
      );
    });
  });

  group('buildTrendBuckets', () {
    test('week includes zero days for sparse daily series', () {
      final window = statsRangeWindow(StatsRange.week);
      final today = DateTime(
        window.endExclusive.year,
        window.endExclusive.month,
        window.endExclusive.day - 1,
      );
      final earlier = DateTime(
        today.year,
        today.month,
        today.day - 3,
      );
      final points = [
        StatsDailyPoint(day: earlier, totalSeconds: 30),
        StatsDailyPoint(day: today, totalSeconds: 90),
      ];

      final buckets = buildTrendBuckets(points, StatsRange.week);

      expect(buckets, hasLength(7));
      for (var i = 0; i < 7; i++) {
        final expectedDay = DateTime(
          window.start.year,
          window.start.month,
          window.start.day + i,
        );
        final bucket = buckets[i];
        expect(bucket.start, expectedDay);
        expect(bucket.day, expectedDay);
        expect(bucket.isDaily, isTrue);
        expect(bucket.label, isNotEmpty);
        final expectedSeconds = expectedDay == earlier
            ? 30
            : expectedDay == today
            ? 90
            : 0;
        expect(bucket.totalSeconds, expectedSeconds);
      }
    });

    test('month produces 30 daily buckets covering zero days', () {
      final window = statsRangeWindow(StatsRange.month);
      final today = DateTime(
        window.endExclusive.year,
        window.endExclusive.month,
        window.endExclusive.day - 1,
      );
      final points = [
        StatsDailyPoint(day: window.start, totalSeconds: 45),
        StatsDailyPoint(day: today, totalSeconds: 15),
      ];

      final buckets = buildTrendBuckets(points, StatsRange.month);

      expect(buckets, hasLength(30));
      expect(buckets.first.start, window.start);
      expect(buckets.first.totalSeconds, 45);
      expect(buckets.last.start, today);
      expect(buckets.last.totalSeconds, 15);
      expect(buckets.every((b) => b.isDaily && b.day != null), isTrue);
      expect(
        buckets.fold<int>(0, (sum, b) => sum + b.totalSeconds),
        60,
      );
    });

    test('today produces a single daily bucket', () {
      final window = statsRangeWindow(StatsRange.today);

      final buckets = buildTrendBuckets(
        [StatsDailyPoint(day: window.start, totalSeconds: 12)],
        StatsRange.today,
      );

      expect(buckets, hasLength(1));
      expect(buckets.single.start, window.start);
      expect(buckets.single.day, window.start);
      expect(buckets.single.isDaily, isTrue);
      expect(buckets.single.totalSeconds, 12);
    });

    test('year produces monthly buckets for touched months', () {
      final window = statsRangeWindow(StatsRange.year);
      final lastDay = DateTime(
        window.endExclusive.year,
        window.endExclusive.month,
        window.endExclusive.day - 1,
      );
      final firstMonth = DateTime(window.start.year, window.start.month, 1);
      final lastMonth = DateTime(lastDay.year, lastDay.month, 1);
      var expectedCount = 0;
      for (
        var month = firstMonth;
        !month.isAfter(lastMonth);
        month = DateTime(month.year, month.month + 1)
      ) {
        expectedCount++;
      }
      final points = [
        StatsDailyPoint(day: window.start, totalSeconds: 100),
        StatsDailyPoint(day: lastDay, totalSeconds: 50),
      ];

      final buckets = buildTrendBuckets(points, StatsRange.year);

      expect(buckets, hasLength(expectedCount));
      expect(buckets.first.start, firstMonth);
      expect(buckets.last.start, lastMonth);
      expect(buckets.first.totalSeconds, 100);
      expect(buckets.last.totalSeconds, 50);
      expect(buckets.every((b) => !b.isDaily && b.day == null), isTrue);
      expect(buckets.every((b) => b.label.isNotEmpty), isTrue);
      expect(
        buckets.fold<int>(0, (sum, b) => sum + b.totalSeconds),
        150,
      );
    });

    test('all trims leading empty months back to the first active month', () {
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final firstActiveMonth = DateTime(
        todayDate.year,
        todayDate.month - 5,
        1,
      );
      final secondActiveMonth = DateTime(
        todayDate.year,
        todayDate.month - 2,
        1,
      );
      final points = [
        StatsDailyPoint(
          day: DateTime(firstActiveMonth.year, firstActiveMonth.month, 9),
          totalSeconds: 120,
        ),
        StatsDailyPoint(
          day: DateTime(secondActiveMonth.year, secondActiveMonth.month, 2),
          totalSeconds: 60,
        ),
      ];

      final buckets = buildTrendBuckets(points, StatsRange.all);

      final currentMonth = DateTime(todayDate.year, todayDate.month, 1);
      expect(buckets, hasLength(6));
      expect(buckets.first.start, firstActiveMonth);
      expect(buckets.first.totalSeconds, 120);
      expect(buckets[1].totalSeconds, 0);
      expect(buckets[3].start, secondActiveMonth);
      expect(buckets[3].totalSeconds, 60);
      expect(buckets.last.start, currentMonth);
      expect(buckets.last.totalSeconds, 0);
      expect(buckets.every((b) => !b.isDaily && b.day == null), isTrue);
      expect(
        buckets.fold<int>(0, (sum, b) => sum + b.totalSeconds),
        180,
      );
    });

    test('all returns empty when there is no activity', () {
      expect(buildTrendBuckets(const [], StatsRange.all), isEmpty);
      expect(
        buildTrendBuckets(
          [StatsDailyPoint(day: DateTime(2024, 1, 1), totalSeconds: 0)],
          StatsRange.all,
        ),
        isEmpty,
      );
    });
  });

  group('computeDeltaPercent', () {
    test('returns null when previous is not positive', () {
      expect(computeDeltaPercent(100, 0), isNull);
      expect(computeDeltaPercent(100, -5), isNull);
    });

    test('computes positive and negative percentages', () {
      expect(computeDeltaPercent(100, 200), -50);
      expect(computeDeltaPercent(150, 100), 50);
      expect(computeDeltaPercent(100, 100), 0);
    });
  });

  group('averagePerDay', () {
    test('week divides by the 7-day range window', () {
      expect(averagePerDay(700, const [], StatsRange.week), 100);
      expect(averagePerDay(0, const [], StatsRange.week), 0);
    });

    test('all divides by the number of active days', () {
      final points = [
        StatsDailyPoint(day: DateTime(2026, 12, 1), totalSeconds: 100),
        StatsDailyPoint(day: DateTime(2026, 12, 2), totalSeconds: 200),
        StatsDailyPoint(day: DateTime(2026, 12, 3), totalSeconds: 0),
        StatsDailyPoint(day: DateTime(2026, 12, 4), totalSeconds: 300),
      ];

      expect(averagePerDay(600, points, StatsRange.all), 200);
      expect(averagePerDay(0, points, StatsRange.all), 0);
      expect(averagePerDay(600, const [], StatsRange.all), 0);
    });
  });

  group('sortSongRows', () {
    test('sorts stably by time or plays descending', () {
      final rows = [
        songRow('r1', plays: 9, totalSeconds: 100),
        songRow('r2', plays: 2, totalSeconds: 300),
        songRow('r3', plays: 7, totalSeconds: 300),
        songRow('r4', plays: 7, totalSeconds: 200),
      ];

      final byTime = sortSongRows(rows, byTime: true);
      expect(byTime.map((r) => r.songId), ['r2', 'r3', 'r4', 'r1']);

      final byPlays = sortSongRows(rows, byTime: false);
      expect(byPlays.map((r) => r.songId), ['r1', 'r3', 'r4', 'r2']);

      expect(rows.map((r) => r.songId), ['r1', 'r2', 'r3', 'r4']);
      expect(sortSongRows(const [], byTime: true), isEmpty);
    });
  });
}
