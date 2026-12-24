import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/most_played_content.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

StatsSongRow _row(
  String id, {
  String? title,
  String? artist,
  String? album,
  int plays = 0,
  int totalSeconds = 0,
  ModelSongs? song,
}) {
  return StatsSongRow(
    songId: id,
    title: title ?? 'Song $id',
    artist: artist ?? 'Artist $id',
    album: album,
    plays: plays,
    totalSeconds: totalSeconds,
    song: song,
  );
}

Widget _wrap({
  required List<StatsSongRow> songs,
  bool loading = false,
  String? error,
  VoidCallback? onRetry,
  void Function(StatsSongRow row, int index)? onPlay,
  ValueChanged<StatsSongRow>? onOpenAlbum,
}) {
  return MaterialApp(
    home: Scaffold(
      body: MostPlayedContent(
        songs: songs,
        loading: loading,
        error: error,
        onRetry: onRetry ?? () {},
        onPlay: onPlay ?? (_, __) {},
        onOpenAlbum: onOpenAlbum ?? (_) {},
      ),
    ),
  );
}

Finder _mosaicItems() {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> &&
        key.value.startsWith('most-played-mosaic-item-');
  });
}

void main() {
  group('MostPlayedContent', () {
    testWidgets('renders mosaic and 3 rows without RangeError', (tester) async {
      final songs = [
        _row(
          '1',
          title: 'Song One',
          artist: 'Artist One',
          plays: 12,
          totalSeconds: 240,
        ),
        _row('2', title: 'Song Two', plays: 4, totalSeconds: 90),
        _row('3', title: 'Song Three', plays: 1, totalSeconds: 0),
      ];

      await tester.pumpWidget(_wrap(songs: songs));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('most-played-mosaic')), findsOneWidget);
      expect(_mosaicItems(), findsNWidgets(3));
      expect(find.byKey(const ValueKey('most-played-row-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('most-played-row-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('most-played-row-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('most-played-row-3')), findsNothing);
      expect(find.text('Song One'), findsOneWidget);
      expect(find.text('Song Two'), findsOneWidget);
      expect(find.text('Song Three'), findsOneWidget);
      expect(find.text('Artist One'), findsOneWidget);
      expect(find.text('12 plays'), findsOneWidget);
      expect(find.text('4m'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('mosaic renders at most 9 items with 9+ songs', (tester) async {
      final songs = [
        for (var i = 1; i <= 12; i++)
          _row('$i', plays: 13 - i, totalSeconds: 60),
      ];

      await tester.pumpWidget(_wrap(songs: songs));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('most-played-mosaic')), findsOneWidget);
      expect(_mosaicItems(), findsNWidgets(9));
      for (var i = 0; i < 9; i++) {
        expect(
          find.byKey(ValueKey('most-played-mosaic-item-$i')),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('most-played-mosaic-item-9')),
        findsNothing,
      );
    });

    testWidgets('shows empty state with 0 songs', (tester) async {
      await tester.pumpWidget(_wrap(songs: const []));

      expect(find.byType(StatsEmptyView), findsOneWidget);
      expect(find.byKey(const ValueKey('most-played-mosaic')), findsNothing);
      expect(_mosaicItems(), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows loading state while loading', (tester) async {
      await tester.pumpWidget(_wrap(songs: const [], loading: true));

      expect(find.byType(StatsLoadingView), findsOneWidget);
      expect(find.byKey(const ValueKey('most-played-mosaic')), findsNothing);
    });

    testWidgets('shows error and invokes Retry', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _wrap(
          songs: const [],
          error: 'Could not load most played',
          onRetry: () => retries++,
        ),
      );

      expect(find.byType(StatsErrorView), findsOneWidget);
      expect(find.text('Could not load most played'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('tapping row invokes onPlay with row and index', (
      tester,
    ) async {
      final played = <(StatsSongRow, int)>[];
      final first = _row(
        '1',
        title: 'Song One',
        song: ModelSongs(id: '1', title: 'Song One'),
      );
      final second = _row(
        '2',
        title: 'Song Two',
        song: ModelSongs(id: '2', title: 'Song Two'),
      );

      await tester.pumpWidget(
        _wrap(
          songs: [first, second],
          onPlay: (row, index) => played.add((row, index)),
        ),
      );

      await tester.tap(find.text('Song One'));
      await tester.pump();
      expect(played.last.$1, same(first));
      expect(played.last.$2, 0);

      await tester.tap(find.text('Song Two'));
      await tester.pump();
      expect(played.last.$1, same(second));
      expect(played.last.$2, 1);
    });

    testWidgets('trailing album action invokes onOpenAlbum', (tester) async {
      final opened = <StatsSongRow>[];
      var plays = 0;
      final row = _row('1', title: 'Song One', album: 'Album One');

      await tester.pumpWidget(
        _wrap(
          songs: [row],
          onPlay: (_, __) => plays++,
          onOpenAlbum: opened.add,
        ),
      );

      await tester.tap(find.byIcon(Icons.album_outlined));
      await tester.pump();

      expect(opened, hasLength(1));
      expect(opened.single, same(row));
      expect(plays, 0);

      await tester.pumpWidget(
        _wrap(
          songs: [_row('2', title: 'Song Two')],
          onOpenAlbum: opened.add,
        ),
      );
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.album_outlined),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('mostPlayedRowsFromModelSongs', () {
    test('maps ModelSongs fields and play count', () {
      final song = ModelSongs(
        id: 'song-1',
        title: 'Title One',
        artist: 'Artist One',
        album: 'Album One',
        albumId: 'album-1',
        artistId: 'artist-1',
        albumPicture: 'https://example.com/art.png',
        playCount: 7,
      );

      final rows = mostPlayedRowsFromModelSongs([song]);

      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.songId, 'song-1');
      expect(row.title, 'Title One');
      expect(row.artist, 'Artist One');
      expect(row.album, 'Album One');
      expect(row.albumId, 'album-1');
      expect(row.artistId, 'artist-1');
      expect(row.artUri, 'https://example.com/art.png');
      expect(row.plays, 7);
      expect(row.totalSeconds, 0);
      expect(row.song, same(song));
      expect(row.inLibrary, isTrue);
    });

    test('tolerates null fields and missing play count', () {
      final song = ModelSongs();

      final rows = mostPlayedRowsFromModelSongs([song]);

      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.songId, '');
      expect(row.title, '');
      expect(row.artist, '');
      expect(row.album, isNull);
      expect(row.albumId, isNull);
      expect(row.artistId, isNull);
      expect(row.artUri, isNull);
      expect(row.plays, 0);
      expect(row.totalSeconds, 0);
      expect(row.song, same(song));
    });

    test('returns empty list for empty input', () {
      expect(mostPlayedRowsFromModelSongs(const []), isEmpty);
    });
  });
}
