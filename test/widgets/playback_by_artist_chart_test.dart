import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/playback_by_artist_chart.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

const _artists = <StatsArtistRow>[
  StatsArtistRow(
    artistId: 'artist-a',
    artistName: 'Artist A',
    plays: 10,
    totalSeconds: 300,
  ),
  StatsArtistRow(
    artistId: 'artist-b',
    artistName: 'Artist B',
    plays: 5,
    totalSeconds: 200,
  ),
  StatsArtistRow(
    artistId: 'artist-c',
    artistName: 'Artist C',
    plays: 1,
    totalSeconds: 100,
  ),
];

List<StatsArtistRow> _manyArtists() {
  return [
    for (var i = 1; i <= 8; i++)
      StatsArtistRow(
        artistId: 'artist-$i',
        artistName: 'Artist $i',
        plays: i,
        totalSeconds: i * 100,
      ),
  ];
}

Widget _chartView({
  List<StatsArtistRow> artists = _artists,
  bool loading = false,
  String? error,
  bool unsupported = false,
  VoidCallback? onRetry,
  ValueChanged<StatsArtistRow>? onTapArtist,
}) {
  return PlaybackByArtistChart(
    artists: artists,
    loading: loading,
    error: error,
    unsupported: unsupported,
    onRetry: onRetry ?? () {},
    onTapArtist: onTapArtist ?? (_) {},
  );
}

void main() {
  testWidgets('shows all artists and no Others for three artists',
      (tester) async {
    await tester.pumpWidget(_wrap(_chartView()));

    expect(find.text('Artist A'), findsOneWidget);
    expect(find.text('Artist B'), findsOneWidget);
    expect(find.text('Artist C'), findsOneWidget);
    expect(find.text('Others'), findsNothing);
    expect(find.byType(StatsEmptyView), findsNothing);
    expect(find.byType(PieChart), findsOneWidget);

    expect(find.text('5m'), findsOneWidget);
    expect(find.text('10 plays'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('tapping an artist row calls onTapArtist with the row',
      (tester) async {
    StatsArtistRow? tapped;
    await tester.pumpWidget(
      _wrap(_chartView(onTapArtist: (row) => tapped = row)),
    );

    await tester.tap(find.text('Artist C'));
    await tester.pump();

    expect(tapped, same(_artists[2]));
  });

  testWidgets('shows a single Others label and all eight artists with 8 rows',
      (tester) async {
    final artists = _manyArtists();
    await tester.pumpWidget(_wrap(_chartView(artists: artists)));

    expect(find.text('Others'), findsOneWidget);
    for (var i = 1; i <= 8; i++) {
      expect(find.text('Artist $i'), findsOneWidget);
    }

    final pieChart = tester.widget<PieChart>(find.byType(PieChart));
    expect(pieChart.data.sections, hasLength(6));
  });

  testWidgets('shows unsupported message and no pie when unsupported',
      (tester) async {
    await tester.pumpWidget(_wrap(_chartView(unsupported: true)));

    expect(
      find.text('Artist playback stats are not available for this server.'),
      findsOneWidget,
    );
    expect(find.byType(PieChart), findsNothing);
  });

  testWidgets('shows loading view while loading', (tester) async {
    await tester.pumpWidget(
      _wrap(_chartView(artists: const [], loading: true)),
    );

    expect(find.byType(StatsLoadingView), findsOneWidget);
    expect(find.byType(PieChart), findsNothing);
  });

  testWidgets('shows error view and invokes retry callback', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      _wrap(_chartView(
        artists: const [],
        error: 'Could not load artists',
        onRetry: () => retried++,
      )),
    );

    expect(find.byType(StatsErrorView), findsOneWidget);
    expect(find.text('Could not load artists'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retried, 1);
    expect(find.byType(PieChart), findsNothing);
  });

  testWidgets('shows empty view when artists are empty or total is zero',
      (tester) async {
    await tester.pumpWidget(_wrap(_chartView(artists: const [])));

    expect(find.byType(StatsEmptyView), findsOneWidget);
    expect(
      find.text('No artist listening data for this range.'),
      findsOneWidget,
    );
    expect(find.byType(PieChart), findsNothing);

    await tester.pumpWidget(
      _wrap(_chartView(
        artists: const [
          StatsArtistRow(artistId: 'artist-z', artistName: 'Artist Z'),
        ],
      )),
    );

    expect(find.byType(StatsEmptyView), findsOneWidget);
    expect(
      find.text('No artist listening data for this range.'),
      findsOneWidget,
    );
    expect(find.byType(PieChart), findsNothing);
  });

  testWidgets('content is always scrollable for RefreshIndicator',
      (tester) async {
    await tester.pumpWidget(_wrap(_chartView()));

    final scrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect(scrollView.physics, isA<AlwaysScrollableScrollPhysics>());
  });
}
