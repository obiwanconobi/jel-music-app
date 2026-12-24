import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/helpers/mappers.dart';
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

  int artistCalls = 0;
  DateTime? artistStart;
  DateTime? artistEnd;
  List<PlaybackArtistTotal> artistTotals = const [];

  int songCalls = 0;
  DateTime? songsStart;
  DateTime? songsEnd;
  List<PlaybackSongTotal> songTotals = const [];
  Completer<List<PlaybackSongTotal>>? songsCompleter;

  int allTimeCalls = 0;
  List<PlaybackSongTotal> allTimeTotals = const [];

  int dayCalls = 0;
  DateTime? dayArg;
  List<PlaybackDayEvent> dayEvents = const [];

  @override
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  ) async {
    dailyCalls++;
    dailyStart = start;
    dailyEnd = endExclusive;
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
    final completer = songsCompleter;
    if (completer != null) return completer.future;
    return songTotals;
  }

  @override
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day) async {
    dayCalls++;
    dayArg = day;
    return dayEvents;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs() async {
    allTimeCalls++;
    return allTimeTotals;
  }
}

void main() {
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

  group('PlaybackStatsService', () {
    late FakePlaybackStatsSource source;
    late int catalogCalls;
    late Map<String, ModelSongs> catalog;
    late PlaybackStatsService service;

    setUp(() {
      source = FakePlaybackStatsSource();
      catalogCalls = 0;
      catalog = {'s1': songModel('s1')};
      service = PlaybackStatsService(
        source: source,
        songCatalogLoader: () async {
          catalogCalls++;
          return catalog;
        },
        clock: () => fixedNow,
      );
    });

    test(
      'loadDaily(week) fetches previous and current windows once and slices totals',
      () async {
        final currentWindow = statsRangeWindow(StatsRange.week, now: fixedNow);
        final previousWindow = statsPreviousWindow(
          StatsRange.week,
          now: fixedNow,
        )!;
        source.dailyPoints = [
          StatsDailyPoint(
            day: DateTime(2026, 12, 11),
            totalSeconds: 100,
            playCount: 4,
          ),
          StatsDailyPoint(
            day: DateTime(2026, 12, 17),
            totalSeconds: 50,
            playCount: 1,
          ),
          for (var i = 0; i < 7; i++)
            StatsDailyPoint(
              day: DateTime(2026, 12, 18 + i),
              totalSeconds: (i + 1) * 10,
              playCount: i == 1 ? null : i + 1,
            ),
        ];

        final bundle = await service.loadDaily(StatsRange.week);

        expect(source.dailyCalls, 1);
        expect(source.dailyStart, previousWindow.start);
        expect(source.dailyEnd, currentWindow.endExclusive);
        expect(bundle.current, hasLength(7));
        expect(bundle.current.first.day, DateTime(2026, 12, 18));
        expect(bundle.current.last.day, DateTime(2026, 12, 24));
        expect(
          bundle.current.fold<int>(0, (sum, p) => sum + p.totalSeconds),
          280,
        );
        expect(bundle.previousTotalSeconds, 150);
        expect(bundle.hasPrevious, isTrue);
        expect(bundle.dailyPlayCount, 26);
      },
    );

    test('loadDaily(all) uses the all window without previous', () async {
      source.dailyPoints = [
        StatsDailyPoint(
          day: DateTime(2020, 5, 1),
          totalSeconds: 120,
          playCount: 2,
        ),
        StatsDailyPoint(
          day: DateTime(2026, 12, 24),
          totalSeconds: 30,
          playCount: 1,
        ),
        StatsDailyPoint(
          day: DateTime(2026, 12, 25),
          totalSeconds: 999,
          playCount: 5,
        ),
      ];

      final bundle = await service.loadDaily(StatsRange.all);

      expect(source.dailyCalls, 1);
      expect(source.dailyStart, DateTime(2000, 1, 1));
      expect(source.dailyEnd, DateTime(2026, 12, 25));
      expect(bundle.current, hasLength(2));
      expect(bundle.previousTotalSeconds, 0);
      expect(bundle.hasPrevious, isFalse);
      expect(bundle.dailyPlayCount, 3);
    });

    test('loadDaily leaves dailyPlayCount null when no point has playCount', () async {
      source.dailyPoints = [
        StatsDailyPoint(
          day: DateTime(2026, 12, 18),
          totalSeconds: 40,
        ),
      ];

      final bundle = await service.loadDaily(StatsRange.week);

      expect(bundle.dailyPlayCount, isNull);
    });

    test('loadSongs sorts unsorted input by plays desc and caps at 100', () async {
      catalog = {
        for (var i = 0; i < 105; i++) 's$i': songModel('s$i'),
      };
      source.allTimeTotals = [
        for (var i = 0; i < 105; i++)
          PlaybackSongTotal(
            songId: 's$i',
            plays: i,
            totalSeconds: i * 10,
          ),
      ];

      final rows = await service.loadSongs(StatsRange.all);

      expect(rows, hasLength(100));
      expect(rows.first.songId, 's104');
      expect(rows.first.plays, 104);
      expect(rows[1].songId, 's103');
      expect(rows.last.songId, 's5');
      expect(rows.last.plays, 5);
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i - 1].plays, greaterThanOrEqualTo(rows[i].plays));
      }
    });

    test('loadSongs bounded range sorts unsorted input by plays desc', () async {
      catalog = {
        's1': songModel('s1'),
        's2': songModel('s2'),
      };
      source.songTotals = const [
        PlaybackSongTotal(songId: 's1', plays: 1, totalSeconds: 300),
        PlaybackSongTotal(songId: 's2', plays: 9, totalSeconds: 100),
      ];

      final rows = await service.loadSongs(StatsRange.week);

      expect(rows.map((row) => row.songId), ['s2', 's1']);
    });

    test('loadSongs all uses fetchAllTimeSongs and hydrates placeholders', () async {
      catalog = {
        's1': songModel('s1'),
      };
      source.allTimeTotals = const [
        PlaybackSongTotal(songId: 's1', plays: 4, totalSeconds: 200),
        PlaybackSongTotal(songId: 'missing', plays: 2, totalSeconds: 90),
      ];

      final rows = await service.loadSongs(StatsRange.all);

      expect(source.allTimeCalls, 1);
      expect(source.songCalls, 0);
      expect(rows, hasLength(2));
      expect(rows[0].songId, 's1');
      expect(rows[0].title, 'Song s1');
      expect(rows[0].artist, 'Artist s1');
      expect(rows[0].album, 'Album s1');
      expect(rows[0].albumId, 'album-s1');
      expect(rows[0].artistId, 'artist-s1');
      expect(rows[0].artUri, 'https://img/s1');
      expect(rows[0].plays, 4);
      expect(rows[0].totalSeconds, 200);
      expect(rows[0].song, same(catalog['s1']));
      expect(rows[0].inLibrary, isTrue);
      expect(rows[1].songId, 'missing');
      expect(rows[1].title, 'Unknown song');
      expect(rows[1].artist, '');
      expect(rows[1].song, isNull);
      expect(rows[1].plays, 2);
      expect(rows[1].totalSeconds, 90);
      expect(rows[1].inLibrary, isFalse);
    });

    test('loadSongs bounded range calls fetchSongs with window bounds', () async {
      final window = statsRangeWindow(StatsRange.week, now: fixedNow);
      source.songTotals = const [
        PlaybackSongTotal(songId: 's1', plays: 2, totalSeconds: 120),
      ];

      final rows = await service.loadSongs(StatsRange.week);

      expect(source.songCalls, 1);
      expect(source.allTimeCalls, 0);
      expect(source.songsStart, window.start);
      expect(source.songsEnd, window.endExclusive);
      expect(rows.single.title, 'Song s1');
      expect(rows.single.plays, 2);
      expect(rows.single.totalSeconds, 120);
    });

    test('loadDay hydrates known songs, keeps zero seconds and caches', () async {
      final day = DateTime(2026, 12, 18);
      source.dayEvents = [
        PlaybackDayEvent(
          songId: 's1',
          playbackStart: DateTime(2026, 12, 18, 8, 30),
          seconds: 0,
        ),
        PlaybackDayEvent(
          songId: 'missing',
          playbackStart: DateTime(2026, 12, 18, 9),
          seconds: 120,
        ),
      ];

      final events = await service.loadDay(day);

      expect(source.dayCalls, 1);
      expect(source.dayArg, day);
      expect(catalogCalls, 1);
      expect(events, hasLength(2));
      expect(events[0].songId, 's1');
      expect(events[0].song, same(catalog['s1']));
      expect(events[0].seconds, 0);
      expect(events[0].skipped, isTrue);
      expect(events[1].songId, 'missing');
      expect(events[1].song, isNull);
      expect(events[1].seconds, 120);

      await service.loadDay(day);
      await service.loadDay(DateTime(2026, 12, 18, 23));
      expect(source.dayCalls, 1);
      expect(catalogCalls, 1);

      await service.loadDay(day, forceRefresh: true);
      expect(source.dayCalls, 2);
      expect(catalogCalls, 2);
    });

    test('concurrent identical loadSongs calls share one source call', () async {
      final completer = Completer<List<PlaybackSongTotal>>();
      source.songsCompleter = completer;

      final first = service.loadSongs(StatsRange.week);
      final second = service.loadSongs(StatsRange.week);
      await Future<void>.delayed(Duration.zero);

      expect(source.songCalls, 1);
      completer.complete(const [
        PlaybackSongTotal(songId: 's1', plays: 1, totalSeconds: 60),
      ]);

      final results = await Future.wait([first, second]);
      expect(source.songCalls, 1);
      expect(catalogCalls, 1);
      expect(results[0].single.title, 'Song s1');
      expect(results[1].single.title, 'Song s1');
    });

    test('loadArtists throws StatsUnsupportedException when unsupported', () async {
      final unsupported = FakePlaybackStatsSource(supportsArtists: false);
      final unsupportedService = PlaybackStatsService(
        source: unsupported,
        songCatalogLoader: () async => catalog,
        clock: () => fixedNow,
      );

      expect(unsupportedService.supportsArtists, isFalse);
      await expectLater(
        unsupportedService.loadArtists(StatsRange.week),
        throwsA(isA<StatsUnsupportedException>()),
      );
      expect(unsupported.artistCalls, 0);
      expect(unsupported.artistStart, isNull);
      expect(unsupported.artistEnd, isNull);
    });

    test('loadArtists uses provided art and falls back to mapper URL', () async {
      final storage = GetStorage();
      storage.initStorage.catchError((_) => false).ignore();
      storage.writeInMemory('serverUrl', 'https://media.example');
      storage.writeInMemory('ServerType', 'PanAudio');
      addTearDown(() {
        storage.writeInMemory('serverUrl', null);
        storage.writeInMemory('ServerType', null);
      });
      final window = statsRangeWindow(StatsRange.week, now: fixedNow);
      source.artistTotals = const [
        PlaybackArtistTotal(
          artistId: 'a1',
          artistName: 'One',
          plays: 3,
          totalSeconds: 180,
          artUri: 'https://provided/a1',
        ),
        PlaybackArtistTotal(
          artistId: 'a2',
          artistName: 'Two',
          plays: 1,
          totalSeconds: 60,
        ),
      ];

      final artists = await service.loadArtists(StatsRange.week);

      expect(source.artistCalls, 1);
      expect(source.artistStart, window.start);
      expect(source.artistEnd, window.endExclusive);
      expect(artists, hasLength(2));
      expect(artists[0].artistId, 'a1');
      expect(artists[0].artistName, 'One');
      expect(artists[0].plays, 3);
      expect(artists[0].totalSeconds, 180);
      expect(artists[0].artUri, 'https://provided/a1');
      expect(artists[1].artistId, 'a2');
      expect(artists[1].artistName, 'Two');
      expect(
        artists[1].artUri,
        'https://media.example/api/artistArt?artistId=a2',
      );

      await service.loadArtists(StatsRange.week);
      expect(source.artistCalls, 1);
    });

    test('refetches after cache TTL expires', () async {
      var now = fixedNow;
      final ttlService = PlaybackStatsService(
        source: source,
        songCatalogLoader: () async {
          catalogCalls++;
          return catalog;
        },
        cacheTtl: const Duration(minutes: 5),
        clock: () => now,
      );

      await ttlService.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 1);

      now = now.add(const Duration(minutes: 4, seconds: 59));
      await ttlService.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 1);

      now = now.add(const Duration(seconds: 2));
      await ttlService.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 2);
    });

    test('invalidateRange clears range cache and catalog cache', () async {
      await service.loadDaily(StatsRange.week);
      await service.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 1);

      service.invalidateRange(StatsRange.week);
      await service.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 2);

      await service.loadSongs(StatsRange.week);
      await service.loadSongs(StatsRange.week);
      expect(source.songCalls, 1);
      expect(catalogCalls, 1);

      service.invalidateRange(StatsRange.week);
      await service.loadSongs(StatsRange.week);
      expect(source.songCalls, 2);
      expect(catalogCalls, 2);
    });

    test('invalidateDay clears day cache', () async {
      final day = DateTime(2026, 12, 18);
      await service.loadDay(day);
      await service.loadDay(day);
      expect(source.dayCalls, 1);

      service.invalidateDay(day);
      await service.loadDay(day);
      expect(source.dayCalls, 2);
    });

    test('failures are not cached and in-flight entries are cleared', () async {
      source.dailyError = StateError('boom');
      await expectLater(
        service.loadDaily(StatsRange.week),
        throwsA(isA<StateError>()),
      );
      expect(source.dailyCalls, 1);

      source.dailyError = null;
      final bundle = await service.loadDaily(StatsRange.week);
      expect(source.dailyCalls, 2);
      expect(bundle.current, isEmpty);
    });
  });

  group('Mappers.getArtistImageUrl', () {
    test('builds PanAudio and Jellyfin artist art URLs', () {
      final storage = GetStorage();
      storage.initStorage.catchError((_) => false).ignore();
      storage.writeInMemory('serverUrl', 'https://media.example');
      addTearDown(() {
        storage.writeInMemory('serverUrl', null);
        storage.writeInMemory('ServerType', null);
      });
      final mapper = Mappers();

      storage.writeInMemory('ServerType', 'PanAudio');
      expect(
        mapper.getArtistImageUrl('a1'),
        'https://media.example/api/artistArt?artistId=a1',
      );

      storage.writeInMemory('ServerType', 'Jellyfin');
      expect(
        mapper.getArtistImageUrl('a1'),
        'https://media.example/Items/a1/Images/Primary'
        '?fillHeight=480&fillWidth=480&quality=96',
      );

      expect(mapper.getArtistImageUrl(null), '');
      expect(mapper.getArtistImageUrl('  '), '');
    });
  });
}
