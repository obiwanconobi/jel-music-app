import 'package:intl/intl.dart';

import '../models/stats.dart';

class ArtistSlice {
  final String label;
  final int totalSeconds;
  final double percent;
  final bool isOther;
  final StatsArtistRow? artist;

  const ArtistSlice({
    required this.label,
    required this.totalSeconds,
    required this.percent,
    required this.isOther,
    this.artist,
  });
}

List<ArtistSlice> buildArtistSlices(
  List<StatsArtistRow> artists, {
  int topCount = 5,
}) {
  if (artists.isEmpty) return const <ArtistSlice>[];

  final totalSeconds = artists.fold<int>(
    0,
    (sum, artist) => sum + artist.totalSeconds,
  );
  if (totalSeconds <= 0) return const <ArtistSlice>[];

  final indexed = artists.asMap().entries.toList();
  indexed.sort((a, b) {
    final bySeconds = b.value.totalSeconds.compareTo(a.value.totalSeconds);
    if (bySeconds != 0) return bySeconds;
    return a.key.compareTo(b.key);
  });

  final limit = topCount < 0 ? 0 : topCount;
  final topEntries = indexed.take(limit).toList();
  final slices = <ArtistSlice>[
    for (final entry in topEntries)
      ArtistSlice(
        label: entry.value.artistName,
        totalSeconds: entry.value.totalSeconds,
        percent: entry.value.totalSeconds / totalSeconds * 100,
        isOther: false,
        artist: entry.value,
      ),
  ];

  if (indexed.length <= limit) return slices;

  final othersSeconds = indexed
      .skip(limit)
      .fold<int>(0, (sum, entry) => sum + entry.value.totalSeconds);
  slices.add(
    ArtistSlice(
      label: 'Others',
      totalSeconds: othersSeconds,
      percent: othersSeconds / totalSeconds * 100,
      isOther: true,
    ),
  );
  return slices;
}

class TrendBucket {
  final DateTime start;
  final DateTime? day;
  final String label;
  final int totalSeconds;
  final bool isDaily;

  const TrendBucket({
    required this.start,
    this.day,
    required this.label,
    required this.totalSeconds,
    required this.isDaily,
  });
}

List<TrendBucket> buildTrendBuckets(
  List<StatsDailyPoint> points,
  StatsRange range,
) {
  final window = statsRangeWindow(range);
  final dailyTotals = <String, int>{};
  final monthlyTotals = <String, int>{};

  for (final point in points) {
    final day = DateTime(point.day.year, point.day.month, point.day.day);
    if (day.isBefore(window.start) || !day.isBefore(window.endExclusive)) {
      continue;
    }
    final dayKey = _dateKey(day);
    dailyTotals[dayKey] = (dailyTotals[dayKey] ?? 0) + point.totalSeconds;
    final monthKey = _monthKey(day);
    monthlyTotals[monthKey] =
        (monthlyTotals[monthKey] ?? 0) + point.totalSeconds;
  }

  switch (range) {
    case StatsRange.today:
    case StatsRange.week:
    case StatsRange.month:
      return _dailyBuckets(window, range, dailyTotals);
    case StatsRange.year:
    case StatsRange.all:
      return _monthlyBuckets(window, range, monthlyTotals);
  }
}

List<TrendBucket> _dailyBuckets(
  DateWindow window,
  StatsRange range,
  Map<String, int> dailyTotals,
) {
  final dayFormat = range == StatsRange.month
      ? DateFormat('d')
      : DateFormat('EEE');
  final buckets = <TrendBucket>[];
  for (var i = 0; i < window.dayCount; i++) {
    final day = DateTime(
      window.start.year,
      window.start.month,
      window.start.day + i,
    );
    buckets.add(
      TrendBucket(
        start: day,
        day: day,
        label: dayFormat.format(day),
        totalSeconds: dailyTotals[_dateKey(day)] ?? 0,
        isDaily: true,
      ),
    );
  }
  return buckets;
}

List<TrendBucket> _monthlyBuckets(
  DateWindow window,
  StatsRange range,
  Map<String, int> monthlyTotals,
) {
  final lastDay = DateTime(
    window.endExclusive.year,
    window.endExclusive.month,
    window.endExclusive.day - 1,
  );
  final firstMonth = DateTime(window.start.year, window.start.month, 1);
  final lastMonth = DateTime(lastDay.year, lastDay.month, 1);
  final monthFormat = DateFormat('MMM');
  final buckets = <TrendBucket>[];

  for (
    var month = firstMonth;
    !month.isAfter(lastMonth);
    month = DateTime(month.year, month.month + 1)
  ) {
    buckets.add(
      TrendBucket(
        start: month,
        label: monthFormat.format(month),
        totalSeconds: monthlyTotals[_monthKey(month)] ?? 0,
        isDaily: false,
      ),
    );
  }

  if (range != StatsRange.all) return buckets;

  final firstActiveIndex = buckets.indexWhere(
    (bucket) => bucket.totalSeconds > 0,
  );
  if (firstActiveIndex < 0) return const <TrendBucket>[];
  return buckets.sublist(firstActiveIndex);
}

double? computeDeltaPercent(int current, int previous) {
  if (previous <= 0) return null;
  return ((current - previous) / previous) * 100;
}

double averagePerDay(
  int totalSeconds,
  List<StatsDailyPoint> points,
  StatsRange range,
) {
  if (totalSeconds <= 0) return 0;

  if (range == StatsRange.all) {
    final activeDays = <String>{};
    for (final point in points) {
      if (point.totalSeconds <= 0) continue;
      final day = DateTime(point.day.year, point.day.month, point.day.day);
      activeDays.add(_dateKey(day));
    }
    if (activeDays.isEmpty) return 0;
    return totalSeconds / activeDays.length;
  }

  final window = statsRangeWindow(range);
  if (window.dayCount <= 0) return 0;
  return totalSeconds / window.dayCount;
}

List<StatsSongRow> sortSongRows(
  List<StatsSongRow> rows, {
  required bool byTime,
}) {
  final indexed = rows.asMap().entries.toList();
  indexed.sort((a, b) {
    final aValue = byTime ? a.value.totalSeconds : a.value.plays;
    final bValue = byTime ? b.value.totalSeconds : b.value.plays;
    final byValue = bValue.compareTo(aValue);
    if (byValue != 0) return byValue;
    return a.key.compareTo(b.key);
  });
  return [for (final entry in indexed) entry.value];
}

String _dateKey(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

String _monthKey(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';
}
