import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/models/stats.dart';

abstract interface class PlaybackStatsApi {
  Future<dynamic> getPlaybackDays(DateTime start, DateTime end);
  Future<dynamic> getPlaybackArtists(DateTime start, DateTime end);
  Future<dynamic> getPlaybackSongsMonthly(DateTime start, DateTime end);
  Future<dynamic> getPlaybackForDay(DateTime day);
  Future<dynamic> getPlaybackAllTime();
}

abstract class PlaybackStatsSource {
  bool get supportsArtists;
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  );
  Future<List<PlaybackArtistTotal>> fetchArtists(
    DateTime start,
    DateTime endExclusive,
  );
  Future<List<PlaybackSongTotal>> fetchSongs(
    DateTime start,
    DateTime endExclusive,
  );
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day);
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs();
}

class PanAudioStatsSource implements PlaybackStatsSource {
  final PlaybackStatsApi api;
  final String Function(String? artistId)? artistArtUriBuilder;

  PanAudioStatsSource(this.api, {this.artistArtUriBuilder});

  @override
  bool get supportsArtists => true;

  @override
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  ) async {
    final inclusiveEnd = DateTime(
      endExclusive.year,
      endExclusive.month,
      endExclusive.day - 1,
    );
    final raw = await api.getPlaybackDays(start, inclusiveEnd);
    final points = <StatsDailyPoint>[];

    for (final row in _rowsOf(raw)) {
      if (row is! Map) continue;
      final day = _parseDateTime(row['day']);
      if (day == null) continue;
      points.add(
        StatsDailyPoint(day: day, totalSeconds: _asInt(row['totalSeconds'])),
      );
    }

    return points;
  }

  @override
  Future<List<PlaybackArtistTotal>> fetchArtists(
    DateTime start,
    DateTime endExclusive,
  ) async {
    final raw = await api.getPlaybackArtists(start, endExclusive);
    final artists = <PlaybackArtistTotal>[];

    for (final row in _rowsOf(raw)) {
      if (row is! Map) continue;
      final artistId = _nonEmptyString(row['artistId']);
      final artistName = _nonEmptyString(row['artistName']);
      if (artistId == null && artistName == null) continue;
      artists.add(
        PlaybackArtistTotal(
          artistId: artistId,
          artistName: artistName,
          plays: _asInt(row['playCount'] ?? row['playbackCount']),
          totalSeconds: _asInt(row['totalSeconds']),
          artUri: artistArtUriBuilder?.call(artistId),
        ),
      );
    }

    return artists;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchSongs(
    DateTime start,
    DateTime endExclusive,
  ) async {
    final raw = await api.getPlaybackSongsMonthly(start, endExclusive);
    return _mapPanAudioSongTotals(raw);
  }

  @override
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day) async {
    final raw = await api.getPlaybackForDay(day);
    final events = <PlaybackDayEvent>[];

    for (final row in _rowsOf(raw)) {
      if (row is! Map) continue;
      final songId = _nonEmptyString(row['songId']);
      final playbackStart = _parseDateTime(row['playbackStart']);
      if (songId == null || playbackStart == null) continue;
      events.add(
        PlaybackDayEvent(
          songId: songId,
          playbackStart: playbackStart,
          seconds: _asInt(row['seconds']),
        ),
      );
    }

    return events;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs() async {
    final raw = await api.getPlaybackAllTime();
    return _mapPanAudioSongTotals(raw);
  }

  List<PlaybackSongTotal> _mapPanAudioSongTotals(dynamic raw) {
    final songs = <PlaybackSongTotal>[];

    for (final row in _rowsOf(raw)) {
      if (row is! Map) continue;
      final songId = _nonEmptyString(row['songId']);
      if (songId == null) continue;
      songs.add(
        PlaybackSongTotal(
          songId: songId,
          plays: _asInt(row['playbackCount'] ?? row['playCount']),
          totalSeconds: _asInt(row['totalSeconds']),
        ),
      );
    }

    return songs;
  }
}

class JellyfinStatsSource implements PlaybackStatsSource {
  final IHandler handler;
  final Mappers mapper;
  final String Function(String? artistId)? artistArtUriBuilder;

  JellyfinStatsSource(this.handler, {Mappers? mapper, this.artistArtUriBuilder})
    : mapper = mapper ?? Mappers();

  @override
  bool get supportsArtists => false;

  @override
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  ) async {
    final raw = await handler.getPlaybackByDays(start, endExclusive);
    final inclusiveEnd = DateTime(
      endExclusive.year,
      endExclusive.month,
      endExclusive.day - 1,
    );
    final days = mapper.convertRawToPlaybackDaysJellyfin(
      raw,
      start,
      inclusiveEnd,
    );

    final points = <StatsDailyPoint>[];
    for (final item in days) {
      final day = item.Day;
      if (day == null) continue;
      points.add(
        StatsDailyPoint(
          day: day,
          totalSeconds: item.TotalSeconds ?? 0,
          playCount: item.PlayCount,
        ),
      );
    }
    return points;
  }

  @override
  Future<List<PlaybackArtistTotal>> fetchArtists(
    DateTime start,
    DateTime endExclusive,
  ) async {
    throw UnsupportedError(
      'Artist playback stats are not available for Jellyfin',
    );
  }

  @override
  Future<List<PlaybackSongTotal>> fetchSongs(
    DateTime start,
    DateTime endExclusive,
  ) async {
    final raw = await handler.getPlaybackSongsMonthly(start, endExclusive);
    return _mapJellyfinSongTotals(raw);
  }

  @override
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day) async {
    final raw = await handler.getPlaybackForDay(day);
    return _mapJellyfinDayEvents(raw);
  }

  @override
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs() {
    final now = DateTime.now();
    final endExclusive = DateTime(now.year, now.month, now.day + 1);
    return fetchSongs(DateTime(2000, 1, 1), endExclusive);
  }

  List<PlaybackSongTotal> _mapJellyfinSongTotals(dynamic raw) {
    final songs = <PlaybackSongTotal>[];

    for (final row in _rowsOf(raw)) {
      String? songId;
      int plays = 0;
      int totalSeconds = 0;

      if (row is Map) {
        songId = _nonEmptyString(row['ItemId'] ?? row['songId']);
        plays = _asInt(
          row['TotalCount'] ?? row['playbackCount'] ?? row['playCount'],
        );
        totalSeconds = _asInt(row['TotalDuration'] ?? row['totalSeconds']);
      } else if (row is List && row.length > 2) {
        songId = _nonEmptyString(row[2]);
        if (row.length > 5) plays = _asInt(row[5]);
        if (row.length > 6) totalSeconds = _asInt(row[6]);
      } else {
        continue;
      }

      if (songId == null) continue;
      songs.add(
        PlaybackSongTotal(
          songId: songId,
          plays: plays,
          totalSeconds: totalSeconds,
        ),
      );
    }

    return songs;
  }

  List<PlaybackDayEvent> _mapJellyfinDayEvents(dynamic raw) {
    final events = <PlaybackDayEvent>[];

    for (final row in _rowsOf(raw)) {
      String? songId;
      DateTime? playbackStart;
      int seconds = 0;

      if (row is Map) {
        songId = _nonEmptyString(row['ItemId'] ?? row['songId']);
        playbackStart = _parseDateTime(
          row['DateCreated'] ?? row['playbackStart'],
        );
        seconds = _asInt(row['PlayDuration'] ?? row['seconds']);
      } else if (row is List && row.length > 3) {
        songId = _nonEmptyString(row[3]);
        playbackStart = _parseDateTime(row[1]);
        if (row.length > 9) seconds = _asInt(row[9]);
      } else {
        continue;
      }

      if (songId == null || playbackStart == null) continue;
      events.add(
        PlaybackDayEvent(
          songId: songId,
          playbackStart: playbackStart,
          seconds: seconds,
        ),
      );
    }

    return events;
  }
}

Iterable<dynamic> _rowsOf(dynamic raw) {
  if (raw is List) return raw;
  if (raw is Map && raw['results'] is List) {
    return raw['results'] as List;
  }
  return const [];
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  return 0;
}

String? _nonEmptyString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _parseDateTime(dynamic value) {
  if (value is DateTime) return value;
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
