import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/controllers/stats_controller.dart';
import 'package:jel_music/helpers/app_translations.dart';
import 'package:jel_music/helpers/stats_messages.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/services/playback_stats_service.dart';
import 'package:jel_music/services/playback_stats_source.dart';
import 'package:jel_music/widgets/stats_page.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

class FakePlaybackStatsSource implements PlaybackStatsSource {
  FakePlaybackStatsSource({this.supportsArtists = true});

  @override
  final bool supportsArtists;

  int dailyCalls = 0;
  DateTime? dailyStart;
  DateTime? dailyEnd;
  List<StatsDailyPoint> dailyPoints = const [];
  Object? dailyError;
  Future<List<StatsDailyPoint>> Function(DateTime start, DateTime endExclusive)?
  onFetchDaily;

  int artistCalls = 0;
  DateTime? artistStart;
  DateTime? artistEnd;
  List<PlaybackArtistTotal> artistTotals = const [];
  Object? artistError;

  int songCalls = 0;
  DateTime? songsStart;
  DateTime? songsEnd;
  List<PlaybackSongTotal> songTotals = const [];
  Object? songError;

  int allTimeCalls = 0;
  List<PlaybackSongTotal> allTimeTotals = const [];
  Object? allTimeError;

  int dayCalls = 0;
  DateTime? dayArg;
  List<PlaybackDayEvent> dayEvents = const [];
  Object? dayError;

  @override
  Future<List<StatsDailyPoint>> fetchDaily(
    DateTime start,
    DateTime endExclusive,
  ) async {
    dailyCalls++;
    dailyStart = start;
    dailyEnd = endExclusive;
    final handler = onFetchDaily;
    if (handler != null) return await handler(start, endExclusive);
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
    final error = artistError;
    if (error != null) throw error;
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
    final error = songError;
    if (error != null) throw error;
    return songTotals;
  }

  @override
  Future<List<PlaybackDayEvent>> fetchDay(DateTime day) async {
    dayCalls++;
    dayArg = day;
    final error = dayError;
    if (error != null) throw error;
    return dayEvents;
  }

  @override
  Future<List<PlaybackSongTotal>> fetchAllTimeSongs() async {
    allTimeCalls++;
    final error = allTimeError;
    if (error != null) throw error;
    return allTimeTotals;
  }
}

final fixedNow = DateTime(2026, 12, 24, 15, 30);

final catalog = <String, ModelSongs>{
  's1': ModelSongs(
    id: 's1',
    title: 'Library One',
    artist: 'Artist One',
    album: 'Album One',
    albumId: 'album-1',
    artistId: 'artist-1',
  ),
  's2': ModelSongs(
    id: 's2',
    title: 'Library Two',
    artist: 'Artist Two',
    album: 'Album Two',
    albumId: 'album-2',
    artistId: 'artist-2',
  ),
};

class _Harness {
  _Harness({FakePlaybackStatsSource? source})
    : source = source ?? FakePlaybackStatsSource() {
    service = PlaybackStatsService(
      source: this.source,
      songCatalogLoader: () async => catalog,
      clock: () => fixedNow,
    );
    controller = StatsController(service, clock: () => fixedNow);
  }

  final FakePlaybackStatsSource source;
  late final PlaybackStatsService service;
  late final StatsController controller;
}

void seedSource(FakePlaybackStatsSource source) {
  source.dailyPoints = [
    StatsDailyPoint(
      day: DateTime(2026, 12, 18),
      totalSeconds: 120,
      playCount: 2,
    ),
    StatsDailyPoint(
      day: DateTime(2026, 12, 23),
      totalSeconds: 180,
      playCount: 3,
    ),
    StatsDailyPoint(
      day: DateTime(2026, 12, 24),
      totalSeconds: 120,
      playCount: 2,
    ),
    StatsDailyPoint(
      day: DateTime(2026, 11, 25),
      totalSeconds: 90,
      playCount: 1,
    ),
    StatsDailyPoint(
      day: DateTime(2026, 11, 26),
      totalSeconds: 90,
      playCount: 1,
    ),
  ];
  source.artistTotals = const [
    PlaybackArtistTotal(
      artistId: 'a1',
      artistName: 'Artist One',
      plays: 3,
      totalSeconds: 180,
      artUri: '',
    ),
    PlaybackArtistTotal(
      artistId: 'a2',
      artistName: 'Artist Two',
      plays: 2,
      totalSeconds: 120,
      artUri: '',
    ),
  ];
  source.dayEvents = [
    PlaybackDayEvent(
      songId: 's2',
      playbackStart: DateTime(2026, 12, 24, 8, 30),
      seconds: 120,
    ),
  ];
  source.songTotals = const [
    PlaybackSongTotal(songId: 's1', plays: 3, totalSeconds: 120),
  ];
}

Future<void> pumpStatsPage(
  WidgetTester tester,
  StatsController controller,
) async {
  await tester.pumpWidget(
    MaterialApp(home: StatsPage(controller: controller)),
  );
  await tester.pumpAndSettle();
}

Future<void> tapIndicatorDot(WidgetTester tester, int index) async {
  final finder = find.byType(SmoothPageIndicator);
  final indicator = tester.widget<SmoothPageIndicator>(finder);
  final effect = indicator.effect as WormEffect;
  final topLeft = tester.getTopLeft(finder);
  final size = tester.getSize(finder);
  final x =
      -effect.spacing / 2 +
      (index + 0.5) * (effect.dotWidth + effect.spacing);
  await tester.tapAt(topLeft + Offset(x, size.height / 2));
  await tester.pumpAndSettle();
}

ChoiceChip chipFor(WidgetTester tester, String label) {
  return tester.widget<ChoiceChip>(
    find.ancestor(
      of: find.text(label),
      matching: find.byType(ChoiceChip),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslations.load('assets/language/en.json');
  });

  testWidgets('shows week summary, range selector and day tab by default',
      (tester) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    final semantics = tester.ensureSemantics();

    await pumpStatsPage(tester, harness.controller);

    expect(find.text('Statistics'), findsOneWidget);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
    expect(find.text('7m'), findsOneWidget);
    expect(chipFor(tester, 'Week').selected, isTrue);
    expect(harness.controller.range, StatsRange.week);
    expect(harness.controller.selectedTab, 0);
    expect(find.bySemanticsLabel('Day'), findsOneWidget);
    expect(find.text('Library Two'), findsOneWidget);
    expect(find.text('Total time'), findsOneWidget);
    expect(harness.source.dailyCalls, 1);
    expect(harness.source.artistCalls, 1);
    expect(harness.source.dayCalls, 1);
    expect(harness.source.songCalls, 0);

    semantics.dispose();
  });

  testWidgets('tapping Month updates range, summary and source window',
      (tester) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);

    await pumpStatsPage(tester, harness.controller);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();

    expect(harness.controller.range, StatsRange.month);
    expect(chipFor(tester, 'Month').selected, isTrue);
    expect(find.text('Nov 25 – Dec 24, 2026'), findsOneWidget);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsNothing);
    expect(find.text('10m'), findsOneWidget);
    expect(harness.controller.summary!.totalSeconds, 600);

    final monthWindow = statsRangeWindow(StatsRange.month, now: fixedNow);
    final monthPrevious = statsPreviousWindow(
      StatsRange.month,
      now: fixedNow,
    )!;
    expect(harness.source.dailyCalls, 2);
    expect(harness.source.dailyStart, monthPrevious.start);
    expect(harness.source.dailyEnd, monthWindow.endExclusive);
    expect(harness.source.artistCalls, 2);
    expect(harness.source.artistStart, monthWindow.start);
    expect(harness.source.artistEnd, monthWindow.endExclusive);
    expect(harness.source.dayCalls, 1);
  });

  testWidgets('indicator dot switches tab and loads songs lazily once',
      (tester) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    final semantics = tester.ensureSemantics();

    await pumpStatsPage(tester, harness.controller);
    expect(harness.controller.selectedTab, 0);
    expect(harness.source.songCalls, 0);

    await tapIndicatorDot(tester, 1);

    expect(harness.controller.selectedTab, 1);
    expect(harness.source.songCalls, 1);
    expect(find.bySemanticsLabel('Songs'), findsOneWidget);
    expect(find.text('Library One'), findsOneWidget);
    expect(find.text('29%'), findsOneWidget);

    await tapIndicatorDot(tester, 3);
    expect(harness.controller.selectedTab, 3);
    expect(find.bySemanticsLabel('Trend'), findsOneWidget);
    expect(harness.source.songCalls, 1);

    await tapIndicatorDot(tester, 0);
    expect(harness.controller.selectedTab, 0);
    expect(harness.source.songCalls, 1);

    await tapIndicatorDot(tester, 1);
    expect(harness.controller.selectedTab, 1);
    expect(harness.source.songCalls, 1);
    expect(find.text('Library One'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('initial failure shows Retry and recovers after tapping it',
      (tester) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    harness.source.dailyError = Exception('network down');
    harness.source.dayError = Exception('day down');

    await pumpStatsPage(tester, harness.controller);

    expect(find.text('Retry'), findsNWidgets(2));
    expect(find.text(statsLoadErrorMessage), findsNWidgets(2));
    expect(find.textContaining('network down'), findsNothing);
    expect(find.textContaining('day down'), findsNothing);
    expect(harness.controller.rangeError, statsLoadErrorMessage);
    expect(harness.controller.dayError, statsLoadErrorMessage);

    harness.source.dailyError = null;
    harness.source.dayError = null;

    await tester.tap(find.text('Retry').first);
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsNothing);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
    expect(find.text('Library Two'), findsOneWidget);
    expect(harness.controller.rangeError, isNull);
    expect(harness.controller.dayError, isNull);
    expect(harness.source.dailyCalls, 2);
    expect(harness.source.dayCalls, 2);
  });

  testWidgets('range failure is visible with Retry on the Day tab', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    harness.source.dailyError = Exception(
      'ClientException: HTTP 500 from http://internal.example/api/historydays',
    );

    await pumpStatsPage(tester, harness.controller);

    expect(harness.controller.rangeError, statsLoadErrorMessage);
    expect(harness.controller.dayError, isNull);
    expect(find.text('Library Two'), findsOneWidget);
    expect(find.text(statsLoadErrorMessage), findsOneWidget);
    expect(find.textContaining('http://internal.example'), findsNothing);
    expect(find.textContaining('ClientException'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);

    harness.source.dailyError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(harness.controller.rangeError, isNull);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('artist failure is surfaced in header while summary remains visible', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    harness.source.artistError = Exception(
      'ClientException: HTTP 500 from http://internal.example/api/historyartists',
    );

    await pumpStatsPage(tester, harness.controller);

    expect(harness.controller.artistsError, statsLoadErrorMessage);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
    expect(find.text(statsLoadErrorMessage), findsOneWidget);
    expect(find.textContaining('http://internal.example'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('app-bar refresh shows progress feedback and disables repeat taps', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);
    await pumpStatsPage(tester, harness.controller);

    final completer = Completer<List<StatsDailyPoint>>();
    harness.source.onFetchDaily = (_, __) => completer.future;

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();

    expect(harness.controller.refreshing, isTrue);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(harness.source.dailyPoints);
    await tester.pumpAndSettle();

    expect(harness.controller.refreshing, isFalse);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('unsupported artists source shows message without artist request',
      (tester) async {
    final source = FakePlaybackStatsSource(supportsArtists: false);
    source.dailyPoints = [
      StatsDailyPoint(
        day: DateTime(2026, 12, 24),
        totalSeconds: 300,
        playCount: 4,
      ),
    ];
    final harness = _Harness(source: source);
    addTearDown(harness.controller.dispose);
    final semantics = tester.ensureSemantics();

    await pumpStatsPage(tester, harness.controller);

    expect(harness.controller.artistsUnsupported, isTrue);
    expect(harness.source.artistCalls, 0);
    expect(find.text('—'), findsOneWidget);

    await tapIndicatorDot(tester, 2);

    expect(harness.controller.selectedTab, 2);
    expect(harness.source.artistCalls, 0);
    expect(
      find.text('Artist playback stats are not available for this server.'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Artists'), findsWidgets);

    semantics.dispose();
  });

  testWidgets('refresh failure keeps data and shows retry banner',
      (tester) async {
    final harness = _Harness();
    addTearDown(harness.controller.dispose);
    seedSource(harness.source);

    await pumpStatsPage(tester, harness.controller);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);

    harness.source.dailyError = Exception('refresh failed');
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    expect(harness.controller.hasRefreshError, isTrue);
    expect(find.text('Dec 18 – Dec 24, 2026'), findsOneWidget);
    expect(find.text('Refresh failed. Showing cached data.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    harness.source.dailyError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(harness.controller.hasRefreshError, isFalse);
    expect(find.text('Refresh failed. Showing cached data.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });
}
