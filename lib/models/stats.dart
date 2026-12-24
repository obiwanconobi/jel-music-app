import 'songs.dart';

enum StatsRange { today, week, month, year, all }

class DateWindow {
  final DateTime start;
  final DateTime endExclusive;

  const DateWindow({required this.start, required this.endExclusive});

  int get dayCount => DateTime.utc(
    endExclusive.year,
    endExclusive.month,
    endExclusive.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
}

DateWindow statsRangeWindow(StatsRange range, {DateTime? now}) {
  final anchor = now ?? DateTime.now();
  final today = DateTime(anchor.year, anchor.month, anchor.day);
  final endExclusive = DateTime(today.year, today.month, today.day + 1);

  switch (range) {
    case StatsRange.today:
      return DateWindow(start: today, endExclusive: endExclusive);
    case StatsRange.week:
      return DateWindow(
        start: DateTime(today.year, today.month, today.day - 6),
        endExclusive: endExclusive,
      );
    case StatsRange.month:
      return DateWindow(
        start: DateTime(today.year, today.month, today.day - 29),
        endExclusive: endExclusive,
      );
    case StatsRange.year:
      return DateWindow(
        start: DateTime(today.year, today.month, today.day - 364),
        endExclusive: endExclusive,
      );
    case StatsRange.all:
      return DateWindow(
        start: DateTime(2000, 1, 1),
        endExclusive: endExclusive,
      );
  }
}

DateWindow? statsPreviousWindow(StatsRange range, {DateTime? now}) {
  if (range == StatsRange.all) return null;

  final current = statsRangeWindow(range, now: now);
  final length = current.dayCount;
  return DateWindow(
    start: DateTime(
      current.start.year,
      current.start.month,
      current.start.day - length,
    ),
    endExclusive: current.start,
  );
}

class StatsDailyPoint {
  final DateTime day;
  final int totalSeconds;
  final int? playCount;

  const StatsDailyPoint({
    required this.day,
    this.totalSeconds = 0,
    this.playCount,
  });
}

class PlaybackSongTotal {
  final String songId;
  final int plays;
  final int totalSeconds;

  const PlaybackSongTotal({
    required this.songId,
    this.plays = 0,
    this.totalSeconds = 0,
  });
}

class PlaybackArtistTotal {
  final String? artistId;
  final String? artistName;
  final int plays;
  final int totalSeconds;
  final String? artUri;

  const PlaybackArtistTotal({
    this.artistId,
    this.artistName,
    this.plays = 0,
    this.totalSeconds = 0,
    this.artUri,
  });
}

class PlaybackDayEvent {
  final String songId;
  final DateTime playbackStart;
  final int seconds;

  const PlaybackDayEvent({
    required this.songId,
    required this.playbackStart,
    this.seconds = 0,
  });
}

class StatsSongRow {
  final String songId;
  final String title;
  final String artist;
  final String? album;
  final String? albumId;
  final String? artistId;
  final String? artUri;
  final int plays;
  final int totalSeconds;
  final ModelSongs? song;

  const StatsSongRow({
    required this.songId,
    this.title = '',
    this.artist = '',
    this.album,
    this.albumId,
    this.artistId,
    this.artUri,
    this.plays = 0,
    this.totalSeconds = 0,
    this.song,
  });

  bool get inLibrary => song != null;
}

class StatsArtistRow {
  final String? artistId;
  final String artistName;
  final int plays;
  final int totalSeconds;
  final String? artUri;

  const StatsArtistRow({
    this.artistId,
    this.artistName = '',
    this.plays = 0,
    this.totalSeconds = 0,
    this.artUri,
  });
}

class StatsDayEvent {
  final String songId;
  final DateTime playbackStart;
  final int seconds;
  final ModelSongs? song;

  const StatsDayEvent({
    required this.songId,
    required this.playbackStart,
    this.seconds = 0,
    this.song,
  });

  bool get skipped => seconds < 30;
  String? get album => song?.album;
  String? get artist => song?.artist;
}

class StatsSummary {
  final int totalSeconds;
  final int? plays;
  final int? uniqueArtists;
  final double? deltaPercent;
  final String rangeLabel;

  const StatsSummary({
    this.totalSeconds = 0,
    this.plays,
    this.uniqueArtists,
    this.deltaPercent,
    this.rangeLabel = '',
  });

  bool get showDelta => deltaPercent != null;
}

class StatsDailyBundle {
  final List<StatsDailyPoint> current;
  final int previousTotalSeconds;
  final int? dailyPlayCount;
  final bool hasPrevious;

  const StatsDailyBundle({
    this.current = const [],
    this.previousTotalSeconds = 0,
    this.dailyPlayCount,
    this.hasPrevious = false,
  });
}
