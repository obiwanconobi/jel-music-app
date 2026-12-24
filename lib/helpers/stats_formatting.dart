import 'package:intl/intl.dart';

import '../models/stats.dart';

String formatStatsDuration(int totalSeconds) {
  if (totalSeconds <= 0) return '0s';
  if (totalSeconds < 60) return '${totalSeconds}s';

  final totalMinutes = totalSeconds ~/ 60;
  if (totalMinutes < 60) return '${totalMinutes}m';

  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

String formatClockDuration(int seconds) {
  final safeSeconds = seconds < 0 ? 0 : seconds;
  final minutes = safeSeconds ~/ 60;
  final remainingSeconds = safeSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${remainingSeconds.toString().padLeft(2, '0')}';
}

String formatStatsRangeLabel(StatsRange range, DateWindow window) {
  if (range == StatsRange.all) return 'All time';

  final lastDay = DateTime(
    window.endExclusive.year,
    window.endExclusive.month,
    window.endExclusive.day - 1,
  );
  final singleDayFormat = DateFormat('MMM d, yyyy');
  if (window.dayCount == 1) {
    return singleDayFormat.format(window.start);
  }

  if (window.start.year == lastDay.year) {
    return '${DateFormat('MMM d').format(window.start)} – '
        '${singleDayFormat.format(lastDay)}';
  }
  return '${singleDayFormat.format(window.start)} – '
      '${singleDayFormat.format(lastDay)}';
}

String formatStatsPercent(double value) {
  return '${value.round()}%';
}
