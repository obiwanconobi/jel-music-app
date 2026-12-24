import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/repos/panaudio_repo.dart';
import 'package:jel_music/services/playback_stats_source.dart';

class FakePlaybackStatsApi implements PlaybackStatsApi {
  DateTime? daysStart;
  DateTime? daysEnd;
  DateTime? artistsStart;
  DateTime? artistsEnd;
  DateTime? songsStart;
  DateTime? songsEnd;
  DateTime? dayArg;
  int allTimeCalls = 0;

  dynamic daysResponse = const [];
  dynamic artistsResponse = const [];
  dynamic songsResponse = const [];
  dynamic dayResponse = const [];
  dynamic allTimeResponse = const [];

  @override
  Future<dynamic> getPlaybackDays(DateTime start, DateTime end) async {
    daysStart = start;
    daysEnd = end;
    return daysResponse;
  }

  @override
  Future<dynamic> getPlaybackArtists(DateTime start, DateTime end) async {
    artistsStart = start;
    artistsEnd = end;
    return artistsResponse;
  }

  @override
  Future<dynamic> getPlaybackSongsMonthly(DateTime start, DateTime end) async {
    songsStart = start;
    songsEnd = end;
    return songsResponse;
  }

  @override
  Future<dynamic> getPlaybackForDay(DateTime day) async {
    dayArg = day;
    return dayResponse;
  }

  @override
  Future<dynamic> getPlaybackAllTime() async {
    allTimeCalls++;
    return allTimeResponse;
  }
}

class FakeJellyfinHandler implements IHandler {
  DateTime? daysStart;
  DateTime? daysEnd;
  DateTime? songsStart;
  DateTime? songsEnd;
  DateTime? dayArg;

  dynamic daysResponse = {'results': <dynamic>[]};
  dynamic songsResponse = {'results': <dynamic>[]};
  dynamic dayResponse = {'results': <dynamic>[]};

  @override
  Future<dynamic> getPlaybackByDays(
    DateTime inOldDate,
    DateTime inCurDate,
  ) async {
    daysStart = inOldDate;
    daysEnd = inCurDate;
    return daysResponse;
  }

  @override
  Future<dynamic> getPlaybackSongsMonthly(
    DateTime inOldDate,
    DateTime inCurDate,
  ) async {
    songsStart = inOldDate;
    songsEnd = inCurDate;
    return songsResponse;
  }

  @override
  Future<dynamic> getPlaybackForDay(DateTime day) async {
    dayArg = day;
    return dayResponse;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('PanAudioStatsSource', () {
    late FakePlaybackStatsApi api;
    late PanAudioStatsSource source;

    setUp(() {
      api = FakePlaybackStatsApi();
      source = PanAudioStatsSource(api);
    });

    test(
      'fetchDaily adjusts endExclusive to inclusive server end and maps points',
      () async {
        final start = DateTime(2026, 12, 18);
        final endExclusive = DateTime(2026, 12, 25);
        api.daysResponse = [
          {'day': '2026-12-18T00:00:00.000', 'totalSeconds': 120},
          {'day': '2026-12-24', 'totalSeconds': 45},
          null,
          {'totalSeconds': 99},
          {'day': 'not-a-date', 'totalSeconds': 10},
        ];

        final points = await source.fetchDaily(start, endExclusive);

        expect(api.daysStart, start);
        expect(api.daysEnd, DateTime(2026, 12, 24));
        expect(points, hasLength(2));
        expect(points[0].day, DateTime(2026, 12, 18));
        expect(points[0].totalSeconds, 120);
        expect(points[0].playCount, isNull);
        expect(points[1].day, DateTime(2026, 12, 24));
        expect(points[1].totalSeconds, 45);
      },
    );

    test(
      'fetchDaily subtracts one calendar day across DST boundaries',
      () async {
        await source.fetchDaily(DateTime(2026, 10, 31), DateTime(2026, 11, 2));

        expect(api.daysEnd, DateTime(2026, 11, 1));
      },
    );

    test(
      'fetchArtists passes endExclusive unchanged and maps fields and art',
      () async {
        final start = DateTime(2026, 12, 18);
        final endExclusive = DateTime(2026, 12, 25);
        final artSource = PanAudioStatsSource(
          api,
          artistArtUriBuilder: (artistId) => artistId == null
              ? 'https://art/default'
              : 'https://art/$artistId',
        );
        api.artistsResponse = [
          {
            'artistId': 'a1',
            'artistName': 'Artist One',
            'playCount': 5,
            'totalSeconds': 300,
          },
          {
            'artistId': null,
            'artistName': 'Null Id',
            'playCount': 1,
            'totalSeconds': 20,
          },
          null,
          {'artistId': 'a2'},
        ];

        final artists = await artSource.fetchArtists(start, endExclusive);

        expect(api.artistsStart, start);
        expect(api.artistsEnd, endExclusive);
        expect(artists, hasLength(3));
        expect(artists[0].artistId, 'a1');
        expect(artists[0].artistName, 'Artist One');
        expect(artists[0].plays, 5);
        expect(artists[0].totalSeconds, 300);
        expect(artists[0].artUri, 'https://art/a1');
        expect(artists[1].artistId, isNull);
        expect(artists[1].artistName, 'Null Id');
        expect(artists[1].artUri, 'https://art/default');
        expect(artists[2].artistId, 'a2');
        expect(artists[2].plays, 0);
        expect(artists[2].totalSeconds, 0);
      },
    );

    test(
      'fetchSongs passes endExclusive unchanged and maps partial rows',
      () async {
        final start = DateTime(2026, 12, 18);
        final endExclusive = DateTime(2026, 12, 25);
        api.songsResponse = [
          {'songId': 's1', 'playbackCount': 4, 'totalSeconds': 240},
          {'songId': 's2'},
          {'songId': '', 'playbackCount': 9, 'totalSeconds': 99},
          null,
          {'playbackCount': 3, 'totalSeconds': 60},
        ];

        final songs = await source.fetchSongs(start, endExclusive);

        expect(api.songsStart, start);
        expect(api.songsEnd, endExclusive);
        expect(songs, hasLength(2));
        expect(songs[0].songId, 's1');
        expect(songs[0].plays, 4);
        expect(songs[0].totalSeconds, 240);
        expect(songs[1].songId, 's2');
        expect(songs[1].plays, 0);
        expect(songs[1].totalSeconds, 0);
      },
    );

    test(
      'fetchDay parses ISO playbackStart and keeps zero-second rows',
      () async {
        final day = DateTime(2026, 12, 18);
        api.dayResponse = [
          {
            'songId': 's1',
            'playbackStart': '2026-12-18T08:30:00.000',
            'seconds': 0,
          },
          {
            'songId': 's2',
            'playbackStart': '2026-12-18T09:45:00.000',
            'seconds': 120,
          },
          {'playbackStart': '2026-12-18T10:00:00.000', 'seconds': 30},
          null,
        ];

        final events = await source.fetchDay(day);

        expect(api.dayArg, day);
        expect(events, hasLength(2));
        expect(events[0].songId, 's1');
        expect(events[0].playbackStart, DateTime(2026, 12, 18, 8, 30));
        expect(events[0].seconds, 0);
        expect(events[1].songId, 's2');
        expect(events[1].playbackStart, DateTime(2026, 12, 18, 9, 45));
        expect(events[1].seconds, 120);
      },
    );

    test('fetchAllTimeSongs calls getPlaybackAllTime and maps rows', () async {
      api.allTimeResponse = [
        {'songId': 's1', 'playbackCount': 7, 'totalSeconds': 420},
      ];

      final songs = await source.fetchAllTimeSongs();

      expect(api.allTimeCalls, 1);
      expect(songs, hasLength(1));
      expect(songs.single.songId, 's1');
      expect(songs.single.plays, 7);
      expect(songs.single.totalSeconds, 420);
    });

    test('returns empty lists for null responses', () async {
      api.daysResponse = null;
      api.artistsResponse = null;
      api.songsResponse = null;
      api.dayResponse = null;
      api.allTimeResponse = null;

      expect(
        await source.fetchDaily(DateTime(2026, 12, 18), DateTime(2026, 12, 25)),
        isEmpty,
      );
      expect(
        await source.fetchArtists(
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 25),
        ),
        isEmpty,
      );
      expect(
        await source.fetchSongs(DateTime(2026, 12, 18), DateTime(2026, 12, 25)),
        isEmpty,
      );
      expect(await source.fetchDay(DateTime(2026, 12, 18)), isEmpty);
      expect(await source.fetchAllTimeSongs(), isEmpty);
    });
  });

  group('JellyfinStatsSource', () {
    late FakeJellyfinHandler handler;
    late JellyfinStatsSource source;

    setUp(() {
      handler = FakeJellyfinHandler();
      source = JellyfinStatsSource(handler);
    });

    test(
      'supportsArtists is false and fetchArtists throws UnsupportedError',
      () async {
        expect(source.supportsArtists, isFalse);
        await expectLater(
          source.fetchArtists(DateTime(2026, 12, 18), DateTime(2026, 12, 25)),
          throwsA(isA<UnsupportedError>()),
        );
      },
    );

    test('fetchDaily maps handler response and retains play counts', () async {
      final start = DateTime(2026, 12, 18);
      final endExclusive = DateTime(2026, 12, 25);
      handler.daysResponse = {
        'results': [
          ['2026-12-18', 3, 120],
          ['2026-12-19', 2, 90],
          ['2026-12-20', 0, 0],
          ['2026-12-21', 6, 400],
          ['2026-12-22', 1, 55],
          ['2026-12-23', 4, 210],
          ['2026-12-24', 5, 260],
        ],
      };

      final points = await source.fetchDaily(start, endExclusive);

      expect(handler.daysStart, start);
      expect(handler.daysEnd, endExclusive);
      expect(points, hasLength(7));
      expect(points.first.day, DateTime(2026, 12, 18));
      expect(points.first.totalSeconds, 120);
      expect(points.first.playCount, 3);
      expect(points.last.day, DateTime(2026, 12, 24));
      expect(points.last.totalSeconds, 260);
      expect(points.last.playCount, 5);
    });

    test('fetchSongs maps Jellyfin rows and passes window bounds', () async {
      final start = DateTime(2026, 12, 18);
      final endExclusive = DateTime(2026, 12, 25);
      handler.songsResponse = {
        'results': [
          [10, '2026-12-18T01:00:00Z', 'song-a', 'Song A', 'Audio', '3', '180'],
          [11, '2026-12-19T01:00:00Z', 'missing-count'],
          [12, '2026-12-20T01:00:00Z', '', 'Blank', 'Audio', '9', '99'],
        ],
      };

      final songs = await source.fetchSongs(start, endExclusive);

      expect(handler.songsStart, start);
      expect(handler.songsEnd, endExclusive);
      expect(songs, hasLength(2));
      expect(songs[0].songId, 'song-a');
      expect(songs[0].plays, 3);
      expect(songs[0].totalSeconds, 180);
      expect(songs[1].songId, 'missing-count');
      expect(songs[1].plays, 0);
      expect(songs[1].totalSeconds, 0);
    });

    test(
      'fetchDay maps Jellyfin history rows and keeps zero-second rows',
      () async {
        final day = DateTime(2026, 12, 18);
        handler.dayResponse = {
          'results': [
            [
              1,
              '2026-12-18T08:30:00.000',
              'u',
              'song-a',
              'Song A',
              'Audio',
              null,
              null,
              null,
              '0',
            ],
            [
              2,
              '2026-12-18T09:30:00.000',
              'u',
              'song-b',
              'Song B',
              'Audio',
              null,
              null,
              null,
              '125',
            ],
            [
              3,
              '2026-12-18T10:30:00.000',
              'u',
              '',
              'Blank',
              'Audio',
              null,
              null,
              null,
              '50',
            ],
          ],
        };

        final events = await source.fetchDay(day);

        expect(handler.dayArg, day);
        expect(events, hasLength(2));
        expect(events[0].songId, 'song-a');
        expect(events[0].playbackStart, DateTime(2026, 12, 18, 8, 30));
        expect(events[0].seconds, 0);
        expect(events[1].songId, 'song-b');
        expect(events[1].seconds, 125);
      },
    );

    test(
      'fetchAllTimeSongs uses wide window from 2000-01-01 to tomorrow',
      () async {
        final now = DateTime.now();
        final expectedEnd = DateTime(now.year, now.month, now.day + 1);

        final songs = await source.fetchAllTimeSongs();

        expect(songs, isEmpty);
        expect(handler.songsStart, DateTime(2000, 1, 1));
        expect(handler.songsEnd, expectedEnd);
      },
    );
  });

  group('Mappers.convertRawToPlaybackDaysJellyfin PlayCount', () {
    test('reads PlayCount from list rows', () {
      final mapper = Mappers();
      final days = mapper.convertRawToPlaybackDaysJellyfin(
        {
          'results': [
            ['2026-12-18', 3, 120],
            ['2026-12-19', 5, 180],
            ['2026-12-20', 1, 30],
            ['2026-12-21', 2, 60],
            ['2026-12-22', 4, 90],
            ['2026-12-23', 6, 210],
            ['2026-12-24', 7, 300],
          ],
        },
        DateTime(2026, 12, 18),
        DateTime(2026, 12, 24),
      );

      expect(days, hasLength(7));
      expect(days.first.PlayCount, 3);
      expect(days.last.PlayCount, 7);
    });

    test('reads PlayCount from map rows and defaults missing days to zero', () {
      final mapper = Mappers();
      final days = mapper.convertRawToPlaybackDaysJellyfin(
        {
          'results': [
            {
              'day': '2026-12-18T00:00:00.000',
              'totalSeconds': 120,
              'PlayCount': 4,
            },
          ],
        },
        DateTime(2026, 12, 18),
        DateTime(2026, 12, 24),
      );

      expect(days, hasLength(7));
      expect(days.first.TotalSeconds, 120);
      expect(days.first.PlayCount, 4);
      expect(days[1].Day, DateTime(2026, 12, 19));
      expect(days[1].TotalSeconds, 0);
      expect(days[1].PlayCount, 0);
    });
  });

  group('PanaudioRepo PlaybackStatsApi conformance', () {
    test('PanaudioRepo implements PlaybackStatsApi', () {
      final registeredHere = !GetIt.instance.isRegistered<LogHandler>();
      if (registeredHere) {
        GetIt.instance.registerSingleton<LogHandler>(LogHandler());
      }
      addTearDown(() {
        if (registeredHere) GetIt.instance.unregister<LogHandler>();
      });

      final repo = PanaudioRepo();
      expect(repo, isA<PlaybackStatsApi>());
      final PlaybackStatsApi api = repo;
      expect(api, same(repo));
    });
  });
}
