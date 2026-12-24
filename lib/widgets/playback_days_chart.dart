import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

class PlaybackDaysChart extends StatelessWidget {
  const PlaybackDaysChart({
    super.key,
    required this.points,
    required this.range,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onTapDay,
  });

  final List<StatsDailyPoint> points;
  final StatsRange range;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return _stateScroll(
        StatsErrorView(message: error!, onRetry: onRetry),
      );
    }
    if (loading) {
      return _stateScroll(const StatsLoadingView());
    }

    final buckets = buildTrendBuckets(points, range);
    final totalSeconds = buckets.fold<int>(
      0,
      (sum, bucket) => sum + bucket.totalSeconds,
    );
    final average = averagePerDay(totalSeconds, points, range);
    final bestDay = _bestDay();
    final bestDayText = bestDay == null
        ? ''
        : '${DateFormat('MMM d').format(bestDay.day)} · '
            '${formatStatsDuration(bestDay.totalSeconds)}';

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          _SummaryRow(
            totalText: formatStatsDuration(totalSeconds),
            averageText: formatStatsDuration(average.round()),
            bestDayText: bestDayText,
          ),
          const SizedBox(height: 12),
          if (totalSeconds <= 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: StatsEmptyView(
                message: 'No listening activity in this range.',
              ),
            )
          else if (range == StatsRange.today)
            _TodayCard(totalSeconds: totalSeconds)
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                height: 220,
                child: _TrendBarChart(
                  buckets: buckets,
                  onTapDay: onTapDay,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stateScroll(Widget child) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: child,
      ),
    );
  }

  ({DateTime day, int totalSeconds})? _bestDay() {
    final window = statsRangeWindow(range);
    final totals = <String, int>{};
    final days = <String, DateTime>{};

    for (final point in points) {
      if (point.totalSeconds <= 0) continue;
      final day = DateTime(point.day.year, point.day.month, point.day.day);
      if (day.isBefore(window.start) || !day.isBefore(window.endExclusive)) {
        continue;
      }
      final key = _dateKey(day);
      totals[key] = (totals[key] ?? 0) + point.totalSeconds;
      days[key] = day;
    }

    if (totals.isEmpty) return null;

    String? bestKey;
    var bestSeconds = 0;
    DateTime? bestDate;
    for (final entry in totals.entries) {
      final day = days[entry.key]!;
      final isBetter = entry.value > bestSeconds ||
          (entry.value == bestSeconds &&
              bestDate != null &&
              day.isBefore(bestDate));
      if (isBetter) {
        bestKey = entry.key;
        bestSeconds = entry.value;
        bestDate = day;
      }
    }

    if (bestKey == null || bestDate == null) return null;
    return (day: bestDate, totalSeconds: bestSeconds);
  }

  static String _dateKey(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.totalText,
    required this.averageText,
    required this.bestDayText,
  });

  final String totalText;
  final String averageText;
  final String bestDayText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.canvasColor,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _SummaryMetric(label: 'Total', value: totalText),
            ),
            Expanded(
              child: _SummaryMetric(label: 'Daily average', value: averageText),
            ),
            Expanded(
              child: _SummaryMetric(label: 'Best day', value: bestDayText),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.bodyMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.totalSeconds});

  final int totalSeconds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('trend-today-card'),
      color: theme.canvasColor,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('Today', style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Text(
              formatStatsDuration(totalSeconds),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Total listening time',
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendBarChart extends StatelessWidget {
  const _TrendBarChart({required this.buckets, required this.onTapDay});

  final List<TrendBucket> buckets;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxSeconds = buckets.fold<int>(
      0,
      (max, bucket) => bucket.totalSeconds > max ? bucket.totalSeconds : max,
    );
    final maxY = maxSeconds <= 0 ? 1.0 : maxSeconds * 1.2;
    final barWidth = buckets.length > 20
        ? 6.0
        : buckets.length > 12
            ? 10.0
            : 18.0;
    final labelFontSize = buckets.length > 20 ? 9.0 : 10.0;

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].totalSeconds.toDouble(),
                  width: barWidth,
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(6),
                  backDrawRodData: BackgroundBarChartRodData(
                    show: true,
                    toY: maxY,
                    color: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ),
        ],
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (index < 0 || index >= buckets.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(
                    buckets[index].label,
                    style: TextStyle(
                      fontSize: labelFontSize,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchCallback: (event, response) {
            if (event is! FlTapUpEvent) return;
            final spot = response?.spot;
            if (spot == null) return;
            final index = spot.touchedBarGroupIndex;
            if (index < 0 || index >= buckets.length) return;
            final bucket = buckets[index];
            if (bucket.isDaily && bucket.day != null) {
              onTapDay(bucket.day!);
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (groupIndex < 0 || groupIndex >= buckets.length) return null;
              return BarTooltipItem(
                _tooltipText(buckets[groupIndex]),
                theme.textTheme.labelSmall?.copyWith(color: Colors.white) ??
                    const TextStyle(color: Colors.white, fontSize: 12),
              );
            },
          ),
        ),
      ),
    );
  }

  String _tooltipText(TrendBucket bucket) {
    final date = bucket.isDaily && bucket.day != null
        ? DateFormat('EEE, MMM d, yyyy').format(bucket.day!)
        : DateFormat('MMM yyyy').format(bucket.start);
    return '$date\n${formatStatsDuration(bucket.totalSeconds)}';
  }
}
