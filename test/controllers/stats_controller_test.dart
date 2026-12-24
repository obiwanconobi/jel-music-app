import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/controllers/stats_controller.dart';
import 'package:jel_music/helpers/stats_messages.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/services/playback_stats_service.dart';
import 'package:jel_music/services/playback_stats_source.dart';

class FakePlaybackStatsSource implements PlaybackStatsSource {
  FakePlaybackStatsSource({this.supportsArtists = true});

  @override
  final bool supportsArtists;

  int dailyCalls = 0;
  DateTime? dailyStart;
  DateTime? dailyEnd;
  List<StatsDailyPoint> dailyPoints = const [];
  Object? dailyError;
  Future<List<StatsDailyPoint>> Function(DateTime start, DateTime endExclusive)?
  onFetchDaily;

  int artistCalls = 0;
  DateTime? artistStart;
  DateTime? artistEnd;
  List<PlaybackArtistTotal> artistTotals = const [];
  Object? artistError;

  int songCalls = 0;
  DateTime? songsStart;
  DateTime? songsEnd;
  List<PlaybackSongTotal> songTotals = const [];
  Object? songError;

  int allTimeCalls = 0;
  List<PlaybackSongTotal> allTimeTotals = const [];
  Object? allTimeError;

  int dayCalls = 0;
  DateTime? dayArg;
  List<PlaybackDayEvent> dayEvents = const [];
  Object? dayError;
  Future<List<PlaybackDayEvent>> Function(DateTime day)? onFetchDay;

  @override
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  ) async {
    dailyCalls++;
    dailyStart = start;
    dailyEnd = endExclusive;
    final handler = onFetchDaily;
    if (handler != null) return await handler(start, endExclusive);
    final error = dailyError;
    if (error != null) throw error;
    return dailyPoints;
  }

  @override
  Future<List<PlaybackArtistTotal>> fetchArtists(
    DateTime start,
    DateTime endExclusive,
  ) async {
    artistCalls++;
    artistStart = start;
    artistEnd = endExclusive;
    final error = artistError;
    if (error != null) throw error;
    return artistTotals;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchSongs(
    DateTime start,
    DateTime endExclusive,
  ) async {
    songCalls++;
    songsStart = start;
    songsEnd = endExclusive;
    final error = songError;
    if (error != null) throw error;
    return songTotals;
  }

  @override
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day) async {
    dayCalls++;
    dayArg = day;
    final handler = onFetchDay;
    if (handler != null) return await handler(day);
    final error = dayError;
    if (error != null) throw error;
    return dayEvents;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs() async {
    allTimeCalls++;
    final error = allTimeError;
    if (error != null) throw error;
    return allTimeTotals;
  }
}

class _Harness {
  _Harness({FakePlaybackStatsSource? source})
    : source = source ?? FakePlaybackStatsSource() {
    service = PlaybackStatsService(
      source: this.source,
      songCatalogLoader: () async => catalog,
      cacheTtl: Duration.zero,
      clock: () => fixedNow,
    );
    controller = StatsController(service, clock: () => fixedNow);
  }

  final FakePlaybackStatsSource source;
  late final PlaybackStatsService service;
  late final StatsController controller;
}

final fixedNow = DateTime(2026, 12, 24, 15, 30);

ModelSongs songModel(String id) => ModelSongs(
  id: id,
  title: 'Song $id',
  artist: 'Artist $id',
  album: 'Album $id',
  albumId: 'album-$id',
  artistId: 'artist-$id',
  albumPicture: 'https://img/$id',
);

final Map<String, ModelSongs> catalog = {
  's1': songModel('s1'),
  's2': songModel('s2'),
};

final weekDailyPoints = <StatsDailyPoint>[
  StatsDailyPoint(day: DateTime(2026, 12, 11), totalSeconds: 240, playCount: 4),
  StatsDailyPoint(day: DateTime(2026, 12, 23), totalSeconds: 180, playCount: 2),
  StatsDailyPoint(day: DateTime(2026, 12, 24), totalSeconds: 120, playCount: 3),
];

const weekArtists = [
  PlaybackArtistTotal(
    artistId: 'a1',
    artistName: 'Artist One',
    plays: 3,
    totalSeconds: 180,
  ),
  PlaybackArtistTotal(
    artistId: 'a2',
    artistName: 'Artist Two',
    plays: 2,
    totalSeconds: 120,
  ),
];

final monthDailyPoints = <StatsDailyPoint>[
  StatsDailyPoint(day: DateTime(2026, 10, 26), totalSeconds: 100, playCount: 1),
  StatsDailyPoint(day: DateTime(2026, 12, 1), totalSeconds: 500, playCount: 5),
  StatsDailyPoint(day: DateTime(2026, 12, 24), totalSeconds: 250, playCount: 2),
];

const monthArtists = [
  PlaybackArtistTotal(
    artistId: 'a1',
    artistName: 'Artist One',
    plays: 5,
    totalSeconds: 500,
  ),
  PlaybackArtistTotal(
    artistId: 'a2',
    artistName: 'Artist Two',
    plays: 2,
    totalSeconds: 250,
  ),
];

final todayEvents = <PlaybackDayEvent>[
  PlaybackDayEvent(
    songId: 's1',
    playbackStart: DateTime(2026, 12, 24, 8, 30),
    seconds: 15,
  ),
  PlaybackDayEvent(
    songId: 'missing',
    playbackStart: DateTime(2026, 12, 24, 9),
    seconds: 120,
  ),
];

void seedSource(
  FakePlaybackStatsSource source, {
  bool withDaily = true,
  bool withArtists = true,
}) {
  if (withDaily) source.dailyPoints = weekDailyPoints;
  if (withArtists) source.artistTotals = weekArtists;
  source.dayEvents = todayEvents;
  source.songTotals = const [
    PlaybackSongTotal(songId: 's1', plays: 2, totalSeconds: 120),
  ];
}

void main() {
  group('StatsController', () {
    test(
      'init loads daily, artists and day events and builds summary',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);

        await harness.controller.init();

        expect(harness.controller.range, StatsRange.week);
        expect(harness.controller.selectedTab, 0);
        expect(harness.controller.focusedDay, DateTime(2026, 12, 24));
        expect(harness.controller.loadingRange, isFalse);
        expect(harness.controller.loadingArtists, isFalse);
        expect(harness.controller.loadingDay, isFalse);
        expect(harness.controller.loadingSongs, isFalse);
        expect(harness.controller.refreshing, isFalse);
        expect(harness.controller.artistsUnsupported, isFalse);
        expect(harness.controller.rangeError, isNull);
        expect(harness.controller.artistsError, isNull);
        expect(harness.controller.dayError, isNull);
        expect(harness.controller.songsError, isNull);
        expect(harness.controller.hasRefreshError, isFalse);
        expect(harness.controller.canGoNextDay, isFalse);

        expect(harness.source.dailyCalls, 1);
        expect(harness.source.artistCalls, 1);
        expect(harness.source.dayCalls, 1);
        expect(harness.source.songCalls, 0);
        expect(harness.source.dayArg, DateTime(2026, 12, 24));

        final summary = harness.controller.summary!;
        expect(summary.totalSeconds, 300);
        expect(summary.plays, 5);
        expect(summary.uniqueArtists, 2);
        expect(summary.deltaPercent, closeTo(25.0, 0.0001));
        expect(summary.rangeLabel, 'Dec 18 – Dec 24, 2026');

        final bundle = harness.controller.dailyBundle!;
        expect(bundle.current, hasLength(2));
        expect(bundle.previousTotalSeconds, 240);
        expect(bundle.dailyPlayCount, 5);
        expect(bundle.hasPrevious, isTrue);

        expect(harness.controller.artists, hasLength(2));
        expect(harness.controller.artists!.first.artistName, 'Artist One');
        expect(harness.controller.dayEvents, hasLength(2));
        expect(harness.controller.dayEvents!.first.songId, 's1');
        expect(harness.controller.dayEvents!.first.song, same(catalog['s1']));
        expect(harness.controller.dayEvents!.last.song, isNull);
      },
    );

    test('unsupported artists loads no artist source and keeps summary artists null', () async {
      final source = FakePlaybackStatsSource(supportsArtists: false);
      final harness = _Harness(source: source);
      addTearDown(harness.controller.dispose);
      seedSource(source, withArtists: false);

      await harness.controller.init();

      expect(harness.controller.artistsUnsupported, isTrue);
      expect(harness.controller.artists, isNull);
      expect(harness.controller.artistsError, isNull);
      expect(harness.controller.loadingArtists, isFalse);
      expect(source.artistCalls, 0);
      expect(harness.controller.summary!.uniqueArtists, isNull);
      expect(harness.controller.summary!.plays, 5);
      expect(harness.controller.summary!.totalSeconds, 300);
    });

    test(
      'plays falls back to summed daily play counts when artists unsupported',
      () async {
        final source = FakePlaybackStatsSource(supportsArtists: false);
        final harness = _Harness(source: source);
        addTearDown(harness.controller.dispose);
        source.dailyPoints = [
          StatsDailyPoint(
            day: DateTime(2026, 12, 23),
            totalSeconds: 40,
            playCount: 2,
          ),
          StatsDailyPoint(
            day: DateTime(2026, 12, 24),
            totalSeconds: 60,
            playCount: 3,
          ),
        ];
        source.dayEvents = const [];

        await harness.controller.init();

        final expectedPlays = source.dailyPoints.fold<int>(
          0,
          (sum, point) => sum + (point.playCount ?? 0),
        );
        expect(harness.controller.summary!.plays, expectedPlays);
        expect(harness.controller.dailyBundle!.dailyPlayCount, expectedPlays);
        expect(harness.controller.summary!.uniqueArtists, isNull);
        expect(harness.controller.summary!.deltaPercent, isNull);
      },
    );

    test(
      'selectRange updates summary and label without reloading day',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();
        final dayCallsBefore = harness.source.dayCalls;
        final focusedBefore = harness.controller.focusedDay;

        harness.source.dailyPoints = monthDailyPoints;
        harness.source.artistTotals = monthArtists;

        await harness.controller.selectRange(StatsRange.month);

        expect(harness.controller.range, StatsRange.month);
        expect(harness.controller.summary!.totalSeconds, 750);
        expect(harness.controller.summary!.plays, 7);
        expect(harness.controller.summary!.uniqueArtists, 2);
        expect(
          harness.controller.summary!.deltaPercent,
          closeTo(650.0, 0.0001),
        );
        expect(harness.controller.summary!.rangeLabel, 'Nov 25 – Dec 24, 2026');
        expect(harness.controller.dailyBundle!.current, hasLength(2));
        expect(harness.controller.dailyBundle!.previousTotalSeconds, 100);
        expect(harness.source.dailyCalls, 2);
        expect(harness.source.artistCalls, 2);
        expect(harness.source.dayCalls, dayCallsBefore);
        expect(harness.controller.focusedDay, focusedBefore);
        expect(harness.controller.dayEvents, hasLength(2));
      },
    );

    test('selectRange(all) hides delta', () async {
      final harness = _Harness();
      addTearDown(harness.controller.dispose);
      seedSource(harness.source);
      await harness.controller.init();
      harness.source.dailyPoints = [
        StatsDailyPoint(
          day: DateTime(2020, 5, 1),
          totalSeconds: 100,
          playCount: 1,
        ),
      ];
      harness.source.artistTotals = const [
        PlaybackArtistTotal(
          artistId: 'a1',
          artistName: 'Artist One',
          plays: 1,
          totalSeconds: 100,
        ),
      ];

      await harness.controller.selectRange(StatsRange.all);

      expect(harness.controller.range, StatsRange.all);
      expect(harness.controller.summary!.rangeLabel, 'All time');
      expect(harness.controller.summary!.deltaPercent, isNull);
      expect(harness.controller.summary!.showDelta, isFalse);
    });

    test(
      'selectTab lazily loads songs once and does not refetch on revisit',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();
        expect(harness.source.songCalls, 0);

        await harness.controller.selectTab(1);

        expect(harness.controller.selectedTab, 1);
        expect(harness.source.songCalls, 1);
        expect(harness.controller.songs, hasLength(1));
        expect(harness.controller.songs!.single.title, 'Song s1');
        expect(harness.controller.loadingSongs, isFalse);
        expect(harness.controller.songsError, isNull);

        await harness.controller.selectTab(2);
        expect(harness.controller.selectedTab, 2);
        expect(harness.controller.artists, hasLength(2));
        expect(harness.source.songCalls, 1);
        expect(harness.source.dailyCalls, 1);
        expect(harness.source.artistCalls, 1);

        await harness.controller.selectTab(3);
        expect(harness.controller.selectedTab, 3);
        expect(harness.controller.dailyBundle, isNotNull);
        expect(harness.source.songCalls, 1);
        expect(harness.source.dailyCalls, 1);

        await harness.controller.selectTab(1);
        expect(harness.controller.selectedTab, 1);
        expect(harness.source.songCalls, 1);
        expect(harness.source.dailyCalls, 1);
        expect(harness.source.artistCalls, 1);
      },
    );

    test(
      'selectRange while on Songs tab loads songs for the new range',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();
        await harness.controller.selectTab(1);
        expect(harness.source.songCalls, 1);
        expect(harness.source.songsStart, DateTime(2026, 12, 18));
        expect(harness.source.songsEnd, DateTime(2026, 12, 25));

        harness.source.dailyPoints = monthDailyPoints;
        harness.source.artistTotals = monthArtists;
        harness.source.songTotals = const [
          PlaybackSongTotal(songId: 's2', plays: 4, totalSeconds: 400),
        ];

        await harness.controller.selectRange(StatsRange.month);

        expect(harness.controller.selectedTab, 1);
        expect(harness.source.songCalls, 2);
        expect(harness.source.songsStart, DateTime(2026, 11, 25));
        expect(harness.source.songsEnd, DateTime(2026, 12, 25));
        expect(harness.controller.songs, hasLength(1));
        expect(harness.controller.songs!.single.songId, 's2');
        expect(harness.controller.songs!.single.title, 'Song s2');
        expect(harness.controller.songs!.single.plays, 4);
        expect(harness.controller.loadingSongs, isFalse);
      },
    );

    test(
      'selectDay clamps future dates to today and only reloads day',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();
        final dailyCallsBefore = harness.source.dailyCalls;
        final artistCallsBefore = harness.source.artistCalls;
        final initialDayCalls = harness.source.dayCalls;

        await harness.controller.selectDay(DateTime(2026, 12, 30));

        expect(harness.controller.focusedDay, DateTime(2026, 12, 24));
        expect(harness.controller.canGoNextDay, isFalse);
        expect(harness.source.dayArg, DateTime(2026, 12, 24));
        expect(harness.source.dayCalls, initialDayCalls + 1);
        expect(harness.source.dailyCalls, dailyCallsBefore);
        expect(harness.source.artistCalls, artistCallsBefore);

        harness.source.dayEvents = [
          PlaybackDayEvent(
            songId: 's2',
            playbackStart: DateTime(2026, 12, 20, 10),
            seconds: 200,
          ),
        ];

        await harness.controller.selectDay(DateTime(2026, 12, 20, 18, 45));

        expect(harness.controller.focusedDay, DateTime(2026, 12, 20));
        expect(harness.controller.canGoNextDay, isTrue);
        expect(harness.source.dayArg, DateTime(2026, 12, 20));
        expect(harness.source.dayCalls, initialDayCalls + 2);
        expect(harness.source.dailyCalls, dailyCallsBefore);
        expect(harness.source.artistCalls, artistCallsBefore);
        expect(harness.controller.dayEvents, hasLength(1));
        expect(harness.controller.dayEvents!.single.songId, 's2');

        final dayCallsBeforeRange = harness.source.dayCalls;
        harness.source.dailyPoints = monthDailyPoints;
        harness.source.artistTotals = monthArtists;
        await harness.controller.selectRange(StatsRange.month);

        expect(harness.controller.focusedDay, DateTime(2026, 12, 20));
        expect(harness.controller.canGoNextDay, isTrue);
        expect(harness.source.dayCalls, dayCallsBeforeRange);
      },
    );

    test(
      'stale selectRange responses are ignored after a newer range loads',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();

        final weekCompleter = Completer<List<StatsDailyPoint>>();
        final monthCompleter = Completer<List<StatsDailyPoint>>();
        final weekPreviousStart = statsPreviousWindow(
          StatsRange.week,
          now: fixedNow,
        )!.start;
        final monthPreviousStart = statsPreviousWindow(
          StatsRange.month,
          now: fixedNow,
        )!.start;
        harness.source.onFetchDaily = (start, endExclusive) {
          if (start == weekPreviousStart) return weekCompleter.future;
          if (start == monthPreviousStart) return monthCompleter.future;
          return Future.value(const []);
        };

        final weekFuture = harness.controller.selectRange(StatsRange.week);
        await Future<void>.delayed(Duration.zero);
        final monthFuture = harness.controller.selectRange(StatsRange.month);
        await Future<void>.delayed(Duration.zero);

        monthCompleter.complete(monthDailyPoints);
        await monthFuture;
        expect(harness.controller.range, StatsRange.month);
        expect(harness.controller.summary!.totalSeconds, 750);
        expect(harness.controller.summary!.rangeLabel, 'Nov 25 – Dec 24, 2026');

        weekCompleter.complete(weekDailyPoints);
        await weekFuture;

        expect(harness.controller.range, StatsRange.month);
        expect(harness.controller.summary!.totalSeconds, 750);
        expect(harness.controller.summary!.rangeLabel, 'Nov 25 – Dec 24, 2026');
        expect(harness.controller.dailyBundle!.current, hasLength(2));
        expect(harness.controller.dailyBundle!.previousTotalSeconds, 100);
        expect(harness.controller.loadingRange, isFalse);
        expect(harness.controller.loadingArtists, isFalse);
      },
    );

    test(
      'stale selectDay responses are ignored after a newer day loads',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();

        final firstCompleter = Completer<List<PlaybackDayEvent>>();
        final secondCompleter = Completer<List<PlaybackDayEvent>>();
        harness.source.onFetchDay = (day) {
          if (day == DateTime(2026, 12, 20)) return firstCompleter.future;
          return secondCompleter.future;
        };

        final firstFuture = harness.controller.selectDay(
          DateTime(2026, 12, 20),
        );
        await Future<void>.delayed(Duration.zero);
        final secondFuture = harness.controller.selectDay(
          DateTime(2026, 12, 22),
        );
        await Future<void>.delayed(Duration.zero);

        secondCompleter.complete([
          PlaybackDayEvent(
            songId: 's2',
            playbackStart: DateTime(2026, 12, 22, 11),
            seconds: 90,
          ),
        ]);
        await secondFuture;
        expect(harness.controller.focusedDay, DateTime(2026, 12, 22));
        expect(harness.controller.dayEvents!.single.songId, 's2');

        firstCompleter.complete([
          PlaybackDayEvent(
            songId: 's1',
            playbackStart: DateTime(2026, 12, 20, 11),
            seconds: 90,
          ),
        ]);
        await firstFuture;

        expect(harness.controller.focusedDay, DateTime(2026, 12, 22));
        expect(harness.controller.dayEvents!.single.songId, 's2');
        expect(harness.controller.loadingDay, isFalse);
      },
    );

    test(
      'refresh overlapping an initial day load clears loadingDay and keeps refresh data',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        final initDayCompleter = Completer<List<PlaybackDayEvent>>();
        final refreshDayCompleter = Completer<List<PlaybackDayEvent>>();
        var dayCall = 0;
        harness.source.onFetchDay = (day) {
          dayCall++;
          return dayCall == 1
              ? initDayCompleter.future
              : refreshDayCompleter.future;
        };

        final initFuture = harness.controller.init();
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.loadingDay, isTrue);

        final refreshFuture = harness.controller.refresh();
        await Future<void>.delayed(Duration.zero);

        refreshDayCompleter.complete([
          PlaybackDayEvent(
            songId: 's2',
            playbackStart: DateTime(2026, 12, 24, 12),
            seconds: 60,
          ),
        ]);
        await refreshFuture;
        expect(harness.controller.refreshing, isFalse);
        expect(harness.controller.loadingDay, isFalse);
        expect(harness.controller.dayEvents!.single.songId, 's2');

        initDayCompleter.complete([
          PlaybackDayEvent(
            songId: 's1',
            playbackStart: DateTime(2026, 12, 24, 8),
            seconds: 30,
          ),
        ]);
        await initFuture;
        expect(harness.controller.loadingDay, isFalse);
        expect(harness.controller.dayEvents!.single.songId, 's2');
      },
    );

    test(
      'refresh overlapping a pending selectDay load clears loadingDay',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();

        final dayCompleter = Completer<List<PlaybackDayEvent>>();
        final refreshDayCompleter = Completer<List<PlaybackDayEvent>>();
        var dayCall = 0;
        harness.source.onFetchDay = (day) {
          dayCall++;
          return dayCall == 1
              ? dayCompleter.future
              : refreshDayCompleter.future;
        };

        final selectFuture = harness.controller.selectDay(
          DateTime(2026, 12, 20),
        );
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.loadingDay, isTrue);

        final refreshFuture = harness.controller.refresh();
        await Future<void>.delayed(Duration.zero);
        expect(harness.controller.loadingDay, isFalse);

        refreshDayCompleter.complete(const []);
        await refreshFuture;
        expect(harness.controller.refreshing, isFalse);
        expect(harness.controller.loadingDay, isFalse);

        dayCompleter.complete([
          PlaybackDayEvent(
            songId: 's1',
            playbackStart: DateTime(2026, 12, 20, 8),
            seconds: 30,
          ),
        ]);
        await selectFuture;
        expect(harness.controller.loadingDay, isFalse);
        expect(harness.controller.focusedDay, DateTime(2026, 12, 20));
        expect(harness.controller.dayEvents, isEmpty);
      },
    );

    test('load failures expose friendly messages instead of raw exceptions', () async {
      final harness = _Harness();
      addTearDown(harness.controller.dispose);
      seedSource(harness.source);
      final raw = Exception(
        'ClientException: HTTP 500 from http://internal.example/api/playback',
      );
      harness.source.dailyError = raw;
      harness.source.artistError = raw;
      harness.source.dayError = raw;

      await harness.controller.init();

      expect(harness.controller.rangeError, statsLoadErrorMessage);
      expect(harness.controller.artistsError, statsLoadErrorMessage);
      expect(harness.controller.dayError, statsLoadErrorMessage);
      expect(harness.controller.rangeError, isNot(contains('http://')));
      expect(harness.controller.rangeError, isNot(contains('ClientException')));

      harness.source.dailyError = null;
      harness.source.artistError = null;
      harness.source.dayError = null;
      await harness.controller.init();
      await harness.controller.selectTab(1);
      harness.source.songError = raw;
      await harness.controller.selectRange(StatsRange.month);

      expect(harness.controller.songsError, statsLoadErrorMessage);
    });

    test('refresh failure keeps prior data and sets refresh error until retry succeeds', () async {
      final harness = _Harness();
      addTearDown(harness.controller.dispose);
      seedSource(harness.source);
      await harness.controller.init();

      harness.source.dailyError = StateError('offline');
      harness.source.artistError = StateError('offline');
      harness.source.dayError = StateError('offline');

      await harness.controller.refresh();

      expect(harness.controller.refreshing, isFalse);
      expect(harness.controller.hasRefreshError, isTrue);
      expect(harness.controller.summary, isNotNull);
      expect(harness.controller.summary!.totalSeconds, 300);
      expect(harness.controller.dailyBundle!.current, hasLength(2));
      expect(harness.controller.artists, hasLength(2));
      expect(harness.controller.dayEvents, hasLength(2));
      expect(harness.controller.rangeError, isNull);
      expect(harness.controller.artistsError, isNull);
      expect(harness.controller.dayError, isNull);
      expect(harness.controller.loadingRange, isFalse);
      expect(harness.controller.loadingArtists, isFalse);
      expect(harness.controller.loadingDay, isFalse);

      harness.source.dailyError = null;
      harness.source.artistError = null;
      harness.source.dayError = null;
      harness.source.dailyPoints = [
        StatsDailyPoint(
          day: DateTime(2026, 12, 24),
          totalSeconds: 400,
          playCount: 4,
        ),
      ];
      harness.source.artistTotals = const [
        PlaybackArtistTotal(
          artistId: 'a1',
          artistName: 'Artist One',
          plays: 4,
          totalSeconds: 400,
        ),
      ];

      await harness.controller.retryCurrent();

      expect(harness.controller.hasRefreshError, isFalse);
      expect(harness.controller.refreshing, isFalse);
      expect(harness.controller.summary!.totalSeconds, 400);
      expect(harness.controller.summary!.plays, 4);
      expect(harness.controller.summary!.uniqueArtists, 1);
      expect(harness.controller.dailyBundle!.current, hasLength(1));
    });

    test(
      'refresh on Songs tab refreshes songs and keeps prior data on failure',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        await harness.controller.init();
        await harness.controller.selectTab(1);
        final initialSongCalls = harness.source.songCalls;
        final initialDailyCalls = harness.source.dailyCalls;

        harness.source.songError = StateError('songs offline');

        await harness.controller.refresh();

        expect(harness.source.dailyCalls, initialDailyCalls + 1);
        expect(harness.source.songCalls, initialSongCalls + 1);
        expect(harness.source.dayCalls, 1);
        expect(harness.controller.hasRefreshError, isTrue);
        expect(harness.controller.songs, hasLength(1));
        expect(harness.controller.songsError, isNull);
        expect(harness.controller.summary!.totalSeconds, 300);
      },
    );

    test(
      'initial failure sets range error and retryCurrent recovers',
      () async {
        final harness = _Harness();
        addTearDown(harness.controller.dispose);
        seedSource(harness.source);
        harness.source.dailyError = StateError('offline');
        harness.source.artistError = StateError('offline');
        harness.source.dayError = StateError('offline');

        await harness.controller.init();

        expect(harness.controller.rangeError, isNotNull);
        expect(harness.controller.artistsError, isNotNull);
        expect(harness.controller.dayError, isNotNull);
        expect(harness.controller.summary, isNull);
        expect(harness.controller.dailyBundle, isNull);
        expect(harness.controller.artists, isNull);
        expect(harness.controller.dayEvents, isNull);
        expect(harness.controller.loadingRange, isFalse);
        expect(harness.controller.loadingArtists, isFalse);
        expect(harness.controller.loadingDay, isFalse);
        expect(harness.controller.hasRefreshError, isFalse);

        harness.source.dailyError = null;
        harness.source.artistError = null;
        harness.source.dayError = null;

        await harness.controller.retryCurrent();

        expect(harness.controller.rangeError, isNull);
        expect(harness.controller.artistsError, isNull);
        expect(harness.controller.dayError, isNull);
        expect(harness.controller.hasRefreshError, isFalse);
        expect(harness.controller.summary, isNotNull);
        expect(harness.controller.summary!.totalSeconds, 300);
        expect(harness.controller.summary!.plays, 5);
        expect(harness.controller.summary!.uniqueArtists, 2);
        expect(harness.controller.dayEvents, hasLength(2));
      },
    );

    test(
      'initial failure with unsupported artists skips artist source',
      () async {
        final source = FakePlaybackStatsSource(supportsArtists: false);
        final harness = _Harness(source: source);
        addTearDown(harness.controller.dispose);
        seedSource(source, withArtists: false);
        source.dailyError = StateError('offline');

        await harness.controller.init();

        expect(source.artistCalls, 0);
        expect(harness.controller.artistsUnsupported, isTrue);
        expect(harness.controller.artistsError, isNull);
        expect(harness.controller.rangeError, isNotNull);
        expect(harness.controller.summary, isNull);

        source.dailyError = null;
        await harness.controller.retryCurrent();

        expect(source.artistCalls, 0);
        expect(harness.controller.rangeError, isNull);
        expect(harness.controller.summary!.plays, 5);
        expect(harness.controller.summary!.uniqueArtists, isNull);
      },
    );

    test('retryCurrent retries songs tab error', () async {
      final harness = _Harness();
      addTearDown(harness.controller.dispose);
      seedSource(harness.source);
      await harness.controller.init();
      harness.source.songError = StateError('songs offline');

      await harness.controller.selectTab(1);

      expect(harness.controller.songsError, isNotNull);
      expect(harness.controller.songs, isNull);
      expect(harness.controller.loadingSongs, isFalse);

      harness.source.songError = null;
      await harness.controller.retryCurrent();

      expect(harness.controller.songsError, isNull);
      expect(harness.controller.songs, hasLength(1));
      expect(harness.controller.songs!.single.songId, 's1');
    });

    test('async completions after dispose are ignored', () async {
      final harness = _Harness();
      seedSource(harness.source);
      final completer = Completer<List<StatsDailyPoint>>();
      harness.source.onFetchDaily = (start, endExclusive) => completer.future;

      final future = harness.controller.init();
      await Future<void>.delayed(Duration.zero);
      harness.controller.dispose();

      completer.complete(weekDailyPoints);
      await future;
      expect(harness.controller.summary, isNull);
    });
  });
}
