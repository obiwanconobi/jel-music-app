import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_range_selector.dart';
import 'package:jel_music/widgets/stats_state_views.dart';
import 'package:jel_music/widgets/stats_summary_header.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  group('StatsSummaryHeader', () {
    testWidgets('renders summary values, range label and positive delta',
        (tester) async {
      const summary = StatsSummary(
        totalSeconds: 8040,
        plays: 27,
        uniqueArtists: 12,
        deltaPercent: 12,
        rangeLabel: 'Dec 18 – Dec 24, 2026',
      );

      await tester.pumpWidget(
        _wrap(const StatsSummaryHeader(summary: summary, loading: false)),
      );

      expect(find.text('2h 14m'), findsOneWidget);
      expect(find.text('27'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
      expect(find.text('↑12%'), findsOneWidget);
    });

    testWidgets('renders placeholder for missing plays and negative delta',
        (tester) async {
      const summary = StatsSummary(
        totalSeconds: 5400,
        plays: null,
        uniqueArtists: 3,
        deltaPercent: -8.2,
        rangeLabel: 'This week',
      );

      await tester.pumpWidget(
        _wrap(const StatsSummaryHeader(summary: summary, loading: false)),
      );

      expect(find.text('1h 30m'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('↓8%'), findsOneWidget);
    });

    testWidgets('hides delta badge when deltaPercent is null', (tester) async {
      const summary = StatsSummary(
        totalSeconds: 3600,
        plays: 4,
        uniqueArtists: 2,
        rangeLabel: 'Today',
      );

      await tester.pumpWidget(
        _wrap(const StatsSummaryHeader(summary: summary, loading: false)),
      );

      expect(find.text('1h'), findsOneWidget);
      expect(find.textContaining('↑'), findsNothing);
      expect(find.textContaining('↓'), findsNothing);
    });

    testWidgets('shows loading state while summary is null and loading',
        (tester) async {
      await tester.pumpWidget(
        _wrap(const StatsSummaryHeader(summary: null, loading: true)),
      );

      expect(find.text('Loading stats…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows compact error card with Retry when summary is null',
        (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _wrap(
          StatsSummaryHeader(
            summary: null,
            loading: false,
            error: 'Could not load stats',
            onRetry: () => retries++,
          ),
        ),
      );

      expect(find.text('Could not load stats'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('shows error strip alongside summary when error is set',
        (tester) async {
      const summary = StatsSummary(
        totalSeconds: 3600,
        plays: 4,
        uniqueArtists: 2,
        rangeLabel: 'Today',
      );
      var retries = 0;
      await tester.pumpWidget(
        _wrap(
          StatsSummaryHeader(
            summary: summary,
            loading: false,
            error: 'Could not load artists',
            onRetry: () => retries++,
          ),
        ),
      );

      expect(find.text('1h'), findsOneWidget);
      expect(find.text('Could not load artists'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
    });
  });

  group('StatsRangeSelector', () {
    testWidgets('shows all ranges and reflects selected value', (tester) async {
      await tester.pumpWidget(
        _wrap(
          StatsRangeSelector(
            selected: StatsRange.week,
            onChanged: (_) {},
          ),
        ),
      );

      for (final label in ['Today', 'Week', 'Month', 'Year', 'All']) {
        expect(find.text(label), findsOneWidget);
      }

      final chips = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .toList();
      expect(chips, hasLength(5));
      expect(chips[1].selected, isTrue);
      expect(chips[0].selected, isFalse);
    });

    testWidgets('tapping Month calls onChanged with StatsRange.month',
        (tester) async {
      StatsRange? changed;
      await tester.pumpWidget(
        _wrap(
          StatsRangeSelector(
            selected: StatsRange.today,
            onChanged: (value) => changed = value,
          ),
        ),
      );

      await tester.tap(find.text('Month'));
      await tester.pump();

      expect(changed, StatsRange.month);
    });

    testWidgets('selected chip exposes selected semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          StatsRangeSelector(
            selected: StatsRange.year,
            onChanged: (_) {},
          ),
        ),
      );

      expect(
        tester.getSemantics(find.text('Year')),
        isSemantics(
          label: 'Year',
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('StatsStateViews', () {
    testWidgets('error view tap Retry calls callback', (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        _wrap(
          StatsErrorView(
            message: 'Something went wrong',
            onRetry: () => retried++,
          ),
        ),
      );

      expect(find.text('Something went wrong'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(retried, 1);
    });

    testWidgets('empty view shows message', (tester) async {
      await tester.pumpWidget(
        _wrap(const StatsEmptyView(message: 'No listening history yet')),
      );

      expect(find.text('No listening history yet'), findsOneWidget);
    });

    testWidgets('loading view shows default and custom message',
        (tester) async {
      await tester.pumpWidget(_wrap(const StatsLoadingView()));
      expect(find.text('Loading stats…'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(const StatsLoadingView(message: 'Crunching numbers…')),
      );
      expect(find.text('Crunching numbers…'), findsOneWidget);
    });
  });
}
