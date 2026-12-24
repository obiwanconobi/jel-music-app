import 'dart:ui' show PointerDeviceKind;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/playback_days_chart.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

Widget _chart({
  List<StatsDailyPoint> points = const [],
  StatsRange range = StatsRange.week,
  bool loading = false,
  String? error,
  VoidCallback? onRetry,
  ValueChanged<DateTime>? onTapDay,
}) {
  return PlaybackDaysChart(
    points: points,
    range: range,
    loading: loading,
    error: error,
    onRetry: onRetry ?? () {},
    onTapDay: onTapDay ?? (_) {},
  );
}

void main() {
  testWidgets('shows empty state and no chart for all-zero points',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        _chart(
          points: [
            StatsDailyPoint(day: DateTime(2026, 12, 20), totalSeconds: 0),
          ],
        ),
      ),
    );

    expect(find.byType(StatsEmptyView), findsOneWidget);
    expect(find.text('No listening activity in this range.'), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Daily average'), findsOneWidget);
    expect(find.text('Best day'), findsOneWidget);
  });

  testWidgets('week shows total, average, best day, chart and adaptive labels',
      (tester) async {
    final window = statsRangeWindow(StatsRange.week);
    final today = DateTime(
      window.endExclusive.year,
      window.endExclusive.month,
      window.endExclusive.day - 1,
    );
    final earlier = DateTime(today.year, today.month, today.day - 3);
    final points = [
      StatsDailyPoint(day: earlier, totalSeconds: 600),
      StatsDailyPoint(day: today, totalSeconds: 1800),
    ];

    await tester.pumpWidget(_wrap(_chart(points: points)));

    expect(find.text('40m'), findsOneWidget);
    expect(find.text('5m'), findsOneWidget);
    expect(
      find.text('${DateFormat('MMM d').format(today)} · 30m'),
      findsOneWidget,
    );

    expect(find.byType(StatsEmptyView), findsNothing);
    expect(find.byType(BarChart), findsOneWidget);

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    final buckets = buildTrendBuckets(points, StatsRange.week);
    expect(chart.data.barGroups, hasLength(7));
    expect(chart.data.maxY, greaterThan(0));
    expect(chart.data.maxY, lessThan(1800 * 2));

    for (final bucket in buckets) {
      expect(find.text(bucket.label), findsOneWidget);
    }

    final todayIndex = buckets.indexWhere((b) => b.day == today);
    final group = chart.data.barGroups[todayIndex];
    expect(group.barRods.first.toY, 1800);

    final tooltip = chart.data.barTouchData.touchTooltipData.getTooltipItem(
      group,
      todayIndex,
      group.barRods.first,
      0,
    );
    expect(tooltip, isNotNull);
    expect(
      tooltip!.text,
      contains(DateFormat('EEE, MMM d, yyyy').format(today)),
    );
    expect(tooltip.text, contains('30m'));
  });

  testWidgets('month shows daily bars with day-number labels', (tester) async {
    final window = statsRangeWindow(StatsRange.month);
    final today = DateTime(
      window.endExclusive.year,
      window.endExclusive.month,
      window.endExclusive.day - 1,
    );
    final points = [
      StatsDailyPoint(day: window.start, totalSeconds: 300),
      StatsDailyPoint(day: today, totalSeconds: 900),
    ];

    await tester.pumpWidget(
      _wrap(_chart(points: points, range: StatsRange.month)),
    );

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    final buckets = buildTrendBuckets(points, StatsRange.month);
    expect(chart.data.barGroups, hasLength(30));
    expect(find.text(buckets.first.label), findsWidgets);
    expect(
      find.text('${DateFormat('MMM d').format(today)} · 15m'),
      findsOneWidget,
    );
  });

  testWidgets('shows loading view while loading', (tester) async {
    await tester.pumpWidget(_wrap(_chart(loading: true)));

    expect(find.byType(StatsLoadingView), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('shows error view and invokes retry callback', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      _wrap(
        _chart(
          error: 'Could not load trend',
          onRetry: () => retried++,
        ),
      ),
    );

    expect(find.byType(StatsErrorView), findsOneWidget);
    expect(find.text('Could not load trend'), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retried, 1);
  });

  testWidgets('today renders a single-day total card instead of a bar chart',
      (tester) async {
    final window = statsRangeWindow(StatsRange.today);
    final points = [
      StatsDailyPoint(day: window.start, totalSeconds: 900),
    ];

    await tester.pumpWidget(
      _wrap(_chart(points: points, range: StatsRange.today)),
    );

    expect(find.byType(BarChart), findsNothing);
    expect(find.byType(StatsEmptyView), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('15m'), findsWidgets);
  });

  testWidgets('year uses monthly bars with tooltips and no day drill-down',
      (tester) async {
    final window = statsRangeWindow(StatsRange.year);
    final lastDay = DateTime(
      window.endExclusive.year,
      window.endExclusive.month,
      window.endExclusive.day - 1,
    );
    DateTime? tapped;
    final points = [
      StatsDailyPoint(day: window.start, totalSeconds: 120),
      StatsDailyPoint(day: lastDay, totalSeconds: 60),
    ];

    await tester.pumpWidget(
      _wrap(
        _chart(
          points: points,
          range: StatsRange.year,
          onTapDay: (day) => tapped = day,
        ),
      ),
    );

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    final buckets = buildTrendBuckets(points, StatsRange.year);
    expect(chart.data.barGroups, hasLength(buckets.length));
    expect(chart.data.barGroups.every((g) => g.barRods.single.toY >= 0), isTrue);
    expect(find.text(buckets.first.label), findsWidgets);

    final group = chart.data.barGroups.first;
    final tooltip = chart.data.barTouchData.touchTooltipData.getTooltipItem(
      group,
      0,
      group.barRods.first,
      0,
    );
    expect(tooltip, isNotNull);
    expect(
      tooltip!.text,
      contains(DateFormat('MMM yyyy').format(buckets.first.start)),
    );

    final spot = BarTouchedSpot(
      group,
      0,
      group.barRods.first,
      0,
      null,
      -1,
      FlSpot(0, group.barRods.first.toY),
      Offset.zero,
    );
    chart.data.barTouchData.touchCallback!(
      FlTapUpEvent(TapUpDetails(kind: PointerDeviceKind.touch)),
      BarTouchResponse(spot),
    );
    await tester.pump();

    expect(tapped, isNull);
  });

  testWidgets('all trims leading empty months in the rendered chart',
      (tester) async {
    final today = DateTime.now();
    final firstActiveMonth = DateTime(today.year, today.month - 2, 1);
    final points = [
      StatsDailyPoint(
        day: DateTime(firstActiveMonth.year, firstActiveMonth.month, 9),
        totalSeconds: 120,
      ),
    ];

    await tester.pumpWidget(
      _wrap(_chart(points: points, range: StatsRange.all)),
    );

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups, hasLength(3));
  });

  testWidgets('tapping a daily bar calls onTapDay with that bucket day',
      (tester) async {
    final window = statsRangeWindow(StatsRange.week);
    final today = DateTime(
      window.endExclusive.year,
      window.endExclusive.month,
      window.endExclusive.day - 1,
    );
    DateTime? tapped;
    final points = [
      StatsDailyPoint(day: today, totalSeconds: 900),
    ];

    await tester.pumpWidget(
      _wrap(_chart(points: points, onTapDay: (day) => tapped = day)),
    );

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    final buckets = buildTrendBuckets(points, StatsRange.week);
    final todayIndex = buckets.indexWhere((b) => b.day == today);
    final group = chart.data.barGroups[todayIndex];
    final spot = BarTouchedSpot(
      group,
      todayIndex,
      group.barRods.first,
      0,
      null,
      -1,
      FlSpot(todayIndex.toDouble(), group.barRods.first.toY),
      Offset.zero,
    );

    chart.data.barTouchData.touchCallback!(
      FlTapUpEvent(TapUpDetails(kind: PointerDeviceKind.touch)),
      BarTouchResponse(spot),
    );
    await tester.pump();

    expect(tapped, today);
  });

  testWidgets('content is always scrollable for RefreshIndicator',
      (tester) async {
    await tester.pumpWidget(_wrap(_chart()));

    final scrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect(scrollView.physics, isA<AlwaysScrollableScrollPhysics>());
  });
}
