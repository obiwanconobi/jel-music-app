import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/playback_history_day_list.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

final _focusedDay = DateTime(2026, 12, 24);

List<StatsDayEvent> _events() {
  return [
    StatsDayEvent(
      songId: 'song-zero',
      playbackStart: DateTime(2026, 12, 24, 9, 5),
      seconds: 0,
      song: ModelSongs(
        id: 'song-zero',
        title: 'Zero Song',
        artist: 'Artist A',
        album: 'Album A',
      ),
    ),
    StatsDayEvent(
      songId: 'song-short',
      playbackStart: DateTime(2026, 12, 24, 10, 30),
      seconds: 15,
      song: ModelSongs(
        id: 'song-short',
        title: 'Short Song',
        artist: 'Artist B',
        album: 'Album B',
      ),
    ),
    StatsDayEvent(
      songId: 'song-long',
      playbackStart: DateTime(2026, 12, 24, 11, 0),
      seconds: 200,
      song: ModelSongs(
        id: 'song-long',
        title: 'Long Song',
        artist: 'Artist C',
        album: 'Album C',
      ),
    ),
  ];
}

Widget _dayList({
  DateTime? focusedDay,
  List<StatsDayEvent>? events,
  bool loading = false,
  String? error,
  bool canGoNext = true,
  VoidCallback? onPreviousDay,
  VoidCallback? onNextDay,
  VoidCallback? onToday,
  ValueChanged<DateTime>? onPickDay,
  VoidCallback? onRetry,
  ValueChanged<StatsDayEvent>? onTapEvent,
}) {
  return PlaybackHistoryDayList(
    focusedDay: focusedDay ?? _focusedDay,
    events: events ?? _events(),
    loading: loading,
    error: error,
    canGoNext: canGoNext,
    onPreviousDay: onPreviousDay ?? () {},
    onNextDay: onNextDay ?? () {},
    onToday: onToday ?? () {},
    onPickDay: onPickDay ?? (_) {},
    onRetry: onRetry ?? () {},
    onTapEvent: onTapEvent ?? (_) {},
  );
}

void main() {
  testWidgets('renders event rows with clock durations and skipped labels',
      (tester) async {
    await tester.pumpWidget(_wrap(_dayList()));

    expect(find.text('Zero Song'), findsOneWidget);
    expect(find.text('Short Song'), findsOneWidget);
    expect(find.text('Long Song'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('00:15'), findsOneWidget);
    expect(find.text('03:20'), findsOneWidget);
    expect(find.text('Skipped'), findsNWidgets(2));
    expect(find.text('09:05'), findsOneWidget);
    expect(find.text('10:30'), findsOneWidget);
    expect(find.text('11:00'), findsOneWidget);

    expect(find.text('Total time'), findsOneWidget);
    expect(find.text('3m'), findsOneWidget);
    expect(find.text('Plays'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Skipped plays'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('tapping row invokes onTapEvent with the event', (tester) async {
    StatsDayEvent? tapped;
    final events = _events();
    await tester.pumpWidget(
      _wrap(_dayList(
        events: events,
        onTapEvent: (event) => tapped = event,
      )),
    );

    await tester.tap(find.text('Long Song'));
    await tester.pump();

    expect(tapped, same(events[2]));
  });

  testWidgets('previous, next and Today controls invoke callbacks',
      (tester) async {
    var previous = 0;
    var next = 0;
    var today = 0;
    await tester.pumpWidget(
      _wrap(_dayList(
        onPreviousDay: () => previous++,
        onNextDay: () => next++,
        onToday: () => today++,
      )),
    );

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.tap(find.text('Today'));
    await tester.pump();

    expect(previous, 1);
    expect(next, 1);
    expect(today, 1);
  });

  testWidgets('next arrow is disabled when canGoNext is false', (tester) async {
    var next = 0;
    await tester.pumpWidget(
      _wrap(_dayList(
        canGoNext: false,
        onNextDay: () => next++,
      )),
    );

    final nextButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right),
        matching: find.byType(IconButton),
      ),
    );
    expect(nextButton.onPressed, isNull);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    expect(next, 0);
  });

  testWidgets('date picker button opens picker limited to 2000..today',
      (tester) async {
    await tester.pumpWidget(
      _wrap(_dayList(focusedDay: DateTime(2020, 1, 15))),
    );

    await tester.tap(find.byIcon(Icons.calendar_today_rounded));
    await tester.pumpAndSettle();

    final dialog = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    final now = DateTime.now();
    expect(dialog.firstDate, DateTime(2000, 1, 1));
    expect(dialog.lastDate, DateTime(now.year, now.month, now.day));
  });

  testWidgets('shows error view and invokes retry callback', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      _wrap(_dayList(
        events: const [],
        error: 'Could not load day',
        onRetry: () => retried++,
      )),
    );

    expect(find.byType(StatsErrorView), findsOneWidget);
    expect(find.text('Could not load day'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(retried, 1);
  });

  testWidgets('shows loading view while loading', (tester) async {
    await tester.pumpWidget(
      _wrap(_dayList(events: const [], loading: true)),
    );

    expect(find.byType(StatsLoadingView), findsOneWidget);
  });

  testWidgets('shows empty view when there are no events', (tester) async {
    await tester.pumpWidget(_wrap(_dayList(events: const [])));

    expect(find.byType(StatsEmptyView), findsOneWidget);
  });

  testWidgets('list is always scrollable for RefreshIndicator', (tester) async {
    await tester.pumpWidget(_wrap(_dayList()));

    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.physics, isA<AlwaysScrollableScrollPhysics>());
  });
}
