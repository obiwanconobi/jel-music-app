import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/playback_songs_monthly.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

const _songA = StatsSongRow(
  songId: 'song-a',
  title: 'Song A',
  artist: 'Artist A',
  album: 'Album A',
  albumId: 'album-a',
  plays: 10,
  totalSeconds: 100,
);

const _songB = StatsSongRow(
  songId: 'song-b',
  title: 'Song B',
  artist: 'Artist B',
  album: 'Album B',
  albumId: 'album-b',
  plays: 2,
  totalSeconds: 500,
);

Widget _songsView({
  List<StatsSongRow> songs = const [_songA, _songB],
  int totalSeconds = 600,
  bool loading = false,
  String? error,
  VoidCallback? onRetry,
  void Function(StatsSongRow song, int index)? onPlay,
  ValueChanged<StatsSongRow>? onOpenAlbum,
}) {
  return PlaybackSongsMonthly(
    songs: songs,
    totalSeconds: totalSeconds,
    loading: loading,
    error: error,
    onRetry: onRetry ?? () {},
    onPlay: onPlay ?? (_, __) {},
    onOpenAlbum: onOpenAlbum ?? (_) {},
  );
}

void main() {
  testWidgets('sorts by plays by default and toggles to time sorting',
      (tester) async {
    await tester.pumpWidget(_wrap(_songsView()));

    expect(find.text('Plays'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Song A')).dy,
      lessThan(tester.getTopLeft(find.text('Song B')).dy),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('10 plays'), findsOneWidget);
    expect(find.text('2 plays'), findsOneWidget);
    expect(find.text('1m'), findsOneWidget);
    expect(find.text('8m'), findsOneWidget);
    expect(find.text('17%'), findsOneWidget);
    expect(find.text('83%'), findsOneWidget);

    await tester.tap(find.text('Time'));
    await tester.pump();

    expect(
      tester.getTopLeft(find.text('Song B')).dy,
      lessThan(tester.getTopLeft(find.text('Song A')).dy),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('renders zero share when totalSeconds is not positive',
      (tester) async {
    await tester.pumpWidget(_wrap(_songsView(totalSeconds: 0)));

    expect(find.text('0%'), findsNWidgets(2));
  });

  testWidgets('tapping a row invokes onPlay with row and sorted index',
      (tester) async {
    final played = <(StatsSongRow, int)>[];
    await tester.pumpWidget(
      _wrap(_songsView(onPlay: (song, index) => played.add((song, index)))),
    );

    await tester.tap(find.text('Song A'));
    await tester.pump();
    expect(played.last.$1, same(_songA));
    expect(played.last.$2, 0);

    await tester.tap(find.text('Time'));
    await tester.pump();
    await tester.tap(find.text('Song A'));
    await tester.pump();
    expect(played.last.$1, same(_songA));
    expect(played.last.$2, 1);
  });

  testWidgets('album action invokes onOpenAlbum and is disabled without album',
      (tester) async {
    final opened = <StatsSongRow>[];
    var played = 0;
    await tester.pumpWidget(
      _wrap(_songsView(
        onOpenAlbum: opened.add,
        onPlay: (_, __) => played++,
      )),
    );

    await tester.tap(find.byIcon(Icons.album_outlined).first);
    await tester.pump();
    expect(opened, hasLength(1));
    expect(opened.single, same(_songA));
    expect(played, 0);

    await tester.pumpWidget(
      _wrap(_songsView(
        songs: const [
          StatsSongRow(
            songId: 'song-c',
            title: 'Song C',
            plays: 1,
            totalSeconds: 10,
          ),
        ],
        onOpenAlbum: opened.add,
      )),
    );

    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.album_outlined),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('shows loading view while loading', (tester) async {
    await tester.pumpWidget(
      _wrap(_songsView(songs: const [], loading: true)),
    );

    expect(find.byType(StatsLoadingView), findsOneWidget);
  });

  testWidgets('shows error view and invokes retry callback', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      _wrap(_songsView(
        songs: const [],
        error: 'Could not load songs',
        onRetry: () => retried++,
      )),
    );

    expect(find.byType(StatsErrorView), findsOneWidget);
    expect(find.text('Could not load songs'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retried, 1);
  });

  testWidgets('shows empty view when there are no songs', (tester) async {
    await tester.pumpWidget(_wrap(_songsView(songs: const [])));

    expect(find.byType(StatsEmptyView), findsOneWidget);
  });

  testWidgets('list is always scrollable for RefreshIndicator', (tester) async {
    await tester.pumpWidget(_wrap(_songsView()));

    final listView = tester.widget<ListView>(find.byType(ListView));
    expect(listView.physics, isA<AlwaysScrollableScrollPhysics>());
  });
}
