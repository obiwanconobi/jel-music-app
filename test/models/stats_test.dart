import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';

void main() {
  final now = DateTime(2026, 12, 24, 15, 30);

  group('statsRangeWindow', () {
    test('today is the current calendar day', () {
      final window = statsRangeWindow(StatsRange.today, now: now);

      expect(window.start, DateTime(2026, 12, 24));
      expect(window.endExclusive, DateTime(2026, 12, 25));
      expect(window.dayCount, 1);
    });

    test('week is the last 7 days ending today', () {
      final window = statsRangeWindow(StatsRange.week, now: now);

      expect(window.start, DateTime(2026, 12, 18));
      expect(window.endExclusive, DateTime(2026, 12, 25));
      expect(window.dayCount, 7);
    });

    test('month is the last 30 days ending today', () {
      final window = statsRangeWindow(StatsRange.month, now: now);

      expect(window.start, DateTime(2026, 11, 25));
      expect(window.endExclusive, DateTime(2026, 12, 25));
      expect(window.dayCount, 30);
    });

    test('year is the last 365 days ending today', () {
      final window = statsRangeWindow(StatsRange.year, now: now);

      expect(window.start, DateTime(2025, 12, 25));
      expect(window.endExclusive, DateTime(2026, 12, 25));
      expect(window.dayCount, 365);
    });

    test('all starts at 2000-01-01 and ends tomorrow', () {
      final window = statsRangeWindow(StatsRange.all, now: now);

      expect(window.start, DateTime(2000, 1, 1));
      expect(window.endExclusive, DateTime(2026, 12, 25));
    });

    test('normalizes now to local midnight', () {
      final window = statsRangeWindow(
        StatsRange.today,
        now: DateTime(2026, 12, 24, 23, 59, 59),
      );

      expect(window.start, DateTime(2026, 12, 24));
      expect(window.endExclusive, DateTime(2026, 12, 25));
    });

    test('uses calendar-day arithmetic across DST transitions', () {
      // 2026-11-01 is a fall-back DST transition in US zones and
      // 2026-03-08 is a spring-forward transition.
      for (final dstDay in [
        DateTime(2026, 11, 1, 15, 30),
        DateTime(2026, 3, 8, 15, 30),
      ]) {
        for (final range in StatsRange.values) {
          final window = statsRangeWindow(range, now: dstDay);

          expect(window.start.hour, 0);
          expect(window.start.minute, 0);
          expect(window.endExclusive.hour, 0);
          expect(window.endExclusive.minute, 0);
          expect(
            window.endExclusive,
            DateTime(dstDay.year, dstDay.month, dstDay.day + 1),
          );
        }
        expect(statsRangeWindow(StatsRange.today, now: dstDay).dayCount, 1);
        expect(statsRangeWindow(StatsRange.week, now: dstDay).dayCount, 7);
        expect(statsRangeWindow(StatsRange.month, now: dstDay).dayCount, 30);
        expect(statsRangeWindow(StatsRange.year, now: dstDay).dayCount, 365);
      }
    });
  });

  group('statsPreviousWindow', () {
    test('today compares with yesterday', () {
      final previous = statsPreviousWindow(StatsRange.today, now: now)!;

      expect(previous.start, DateTime(2026, 12, 23));
      expect(previous.endExclusive, DateTime(2026, 12, 24));
    });

    test('week compares with the preceding 7 days', () {
      final previous = statsPreviousWindow(StatsRange.week, now: now)!;

      expect(previous.start, DateTime(2026, 12, 11));
      expect(previous.endExclusive, DateTime(2026, 12, 18));
    });

    test('month compares with the preceding 30 days', () {
      final previous = statsPreviousWindow(StatsRange.month, now: now)!;

      expect(previous.start, DateTime(2026, 10, 26));
      expect(previous.endExclusive, DateTime(2026, 11, 25));
    });

    test('year compares with the preceding 365 days', () {
      final previous = statsPreviousWindow(StatsRange.year, now: now)!;

      expect(previous.start, DateTime(2024, 12, 25));
      expect(previous.endExclusive, DateTime(2025, 12, 25));
    });

    test('bounded windows are immediately preceding and equal length', () {
      for (final range in [
        StatsRange.today,
        StatsRange.week,
        StatsRange.month,
        StatsRange.year,
      ]) {
        final current = statsRangeWindow(range, now: now);
        final previous = statsPreviousWindow(range, now: now)!;

        expect(previous.endExclusive, current.start);
        expect(previous.dayCount, current.dayCount);
      }
    });

    test('all has no previous window', () {
      expect(statsPreviousWindow(StatsRange.all, now: now), isNull);
    });

    test('previous windows use calendar-day arithmetic across DST', () {
      // Week spans the fall-back transition (2026-11-01) and the
      // spring-forward transition (2026-03-08) in US zones.
      final fallBack = statsPreviousWindow(
        StatsRange.week,
        now: DateTime(2026, 11, 3, 12),
      )!;
      expect(fallBack.start, DateTime(2026, 10, 21));
      expect(fallBack.endExclusive, DateTime(2026, 10, 28));
      expect(fallBack.dayCount, 7);

      final springForward = statsPreviousWindow(
        StatsRange.week,
        now: DateTime(2026, 3, 12, 12),
      )!;
      expect(springForward.start, DateTime(2026, 2, 27));
      expect(springForward.endExclusive, DateTime(2026, 3, 6));
      expect(springForward.dayCount, 7);
    });
  });

  group('StatsDayEvent', () {
    StatsDayEvent eventWithSeconds(int seconds) => StatsDayEvent(
      songId: 'song-1',
      playbackStart: DateTime(2026, 12, 24, 15, 30),
      seconds: seconds,
      song: null,
    );

    test('marks plays under 30 seconds as skipped', () {
      expect(eventWithSeconds(0).skipped, isTrue);
      expect(eventWithSeconds(29).skipped, isTrue);
    });

    test('does not mark 30 second plays as skipped', () {
      expect(eventWithSeconds(30).skipped, isFalse);
    });
  });

  group('StatsSongRow', () {
    test('inLibrary reflects whether song is hydrated', () {
      final hydrated = StatsSongRow(
        songId: 'song-1',
        title: 'Song',
        artist: 'Artist',
        album: null,
        albumId: null,
        artistId: null,
        artUri: null,
        plays: 2,
        totalSeconds: 120,
        song: ModelSongs(id: 'song-1', title: 'Song'),
      );
      final missing = StatsSongRow(
        songId: 'song-2',
        title: 'Unknown',
        artist: '',
        album: null,
        albumId: null,
        artistId: null,
        artUri: null,
        plays: 1,
        totalSeconds: 60,
        song: null,
      );

      expect(hydrated.inLibrary, isTrue);
      expect(missing.inLibrary, isFalse);
    });
  });

  group('StatsSummary', () {
    StatsSummary summary({double? deltaPercent}) => StatsSummary(
      totalSeconds: 3600,
      plays: 12,
      uniqueArtists: 4,
      deltaPercent: deltaPercent,
      rangeLabel: 'Dec 18 – Dec 24, 2026',
    );

    test('shows delta when a percent is present', () {
      expect(summary(deltaPercent: 12.6).showDelta, isTrue);
    });

    test('hides delta when percent is null', () {
      expect(summary(deltaPercent: null).showDelta, isFalse);
    });
  });
}
