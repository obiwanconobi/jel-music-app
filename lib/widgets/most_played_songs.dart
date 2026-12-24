import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/controllers/most_played_songs_controller.dart';
import 'package:jel_music/helpers/localisation.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/helpers/stats_messages.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/providers/music_controller_provider.dart';
import 'package:jel_music/services/playback_stats_service.dart';
import 'package:jel_music/widgets/most_played_content.dart';
import 'package:jel_music/widgets/newcontrols.dart';
import 'package:jel_music/widgets/songs_page.dart';
import 'package:sizer/sizer.dart';

class MostPlayedSongs extends StatefulWidget {
  const MostPlayedSongs({super.key});

  @override
  State<MostPlayedSongs> createState() => _MostPlayedSongsState();
}

class _MostPlayedSongsState extends State<MostPlayedSongs> {
  final Mappers _mapper = Mappers();
  late final String _serverType;
  List<StatsSongRow> _songs = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final storedServerType = GetStorage().read('ServerType');
    _serverType = storedServerType is String && storedServerType.isNotEmpty
        ? storedServerType
        : 'Jellyfin';
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    try {
      final rows = await _fetchRows(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _songs = rows;
        _loading = false;
        _error = null;
      });
    } catch (error, stackTrace) {
      await logStatsLoadFailure(
        summary: "Couldn't load most played songs",
        error: error,
        stackTrace: stackTrace,
        source: 'MostPlayedSongs._load',
      );
      if (!mounted) return;
      setState(() {
        _error = mostPlayedLoadErrorMessage;
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _load(forceRefresh: true);
  }

  Future<List<StatsSongRow>> _fetchRows({bool forceRefresh = false}) async {
    if (_serverType == 'PanAudio') {
      return GetIt.instance<PlaybackStatsService>().loadAllTimeSongs(
        forceRefresh: forceRefresh,
      );
    }
    final songs = await GetIt.instance<MostPlayedSongsController>().onInit();
    return mostPlayedRowsFromModelSongs(songs);
  }

  List<ModelSongs> _playableSongs() {
    return [
      for (final row in _songs)
        if (row.song != null) row.song!,
    ];
  }

  void _playSong(StatsSongRow row, int _) {
    if (row.song == null) return;
    final playableRows = [
      for (final candidate in _songs)
        if (candidate.song != null) candidate,
    ];
    var startIndex = playableRows.indexWhere(
      (candidate) =>
          identical(candidate, row) || candidate.songId == row.songId,
    );
    if (startIndex < 0) {
      playableRows.add(row);
      startIndex = playableRows.length - 1;
    }
    final streams = [
      for (final candidate in playableRows)
        _mapper.returnStreamModel(candidate.song!),
    ];
    MusicControllerProvider.of(
      context,
      listen: false,
    ).addPlaylistToQueue(streams, index: startIndex);
  }

  void _openAlbum(StatsSongRow row) {
    final album = row.album;
    if (album == null || album.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SongsPage(albumId: album, artistId: row.artist),
      ),
    );
  }

  void _addAllToQueue() {
    final songs = _playableSongs();
    if (songs.isEmpty) return;
    final playList = [
      for (final song in songs) _mapper.returnStreamModel(song),
    ];
    MusicControllerProvider.of(
      context,
      listen: false,
    ).addPlaylistToQueue(playList);
  }

  void _shuffle() {
    final songs = List<ModelSongs>.from(_playableSongs())..shuffle();
    if (songs.isEmpty) return;
    final playList = [
      for (final song in songs) _mapper.returnStreamModel(song),
    ];
    MusicControllerProvider.of(
      context,
      listen: false,
    ).addPlaylistToQueue(playList);
  }

  Widget _buildActions(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.sp),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          OutlinedButton(
            onPressed: _addAllToQueue,
            child: Text(
              'play'.localise(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          OutlinedButton(
            onPressed: _shuffle,
            child: Text(
              'shuffle'.localise(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasSongs = !_loading && _error == null && _songs.isNotEmpty;
    return SafeArea(
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(
            'most_played_songs_title'.localise(),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        body: Padding(
          padding: EdgeInsets.only(
            top: 0.h,
            left: 16.sp,
            bottom: 10.sp,
            right: 16.sp,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasSongs) _buildActions(context),
              Expanded(
                child: MostPlayedContent(
                  songs: _songs,
                  loading: _loading,
                  error: _error,
                  onRetry: _retry,
                  onPlay: _playSong,
                  onOpenAlbum: _openAlbum,
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: const Controls(),
      ),
    );
  }
}
