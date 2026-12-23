import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:jel_music/controllers/playlist_controller.dart';
import 'package:jel_music/controllers/playlists_controller.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/apihelper.dart';
import 'package:jel_music/helpers/cache_helper.dart';
import 'package:jel_music/helpers/ioclient.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/hive/helpers/albums_hive_helper.dart';
import 'package:jel_music/hive/helpers/artists_hive_helper.dart';
import 'package:jel_music/hive/helpers/songs_hive_helper.dart';
import 'package:jel_music/models/stream.dart';
import 'package:just_audio/just_audio.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rxdart/rxdart.dart';
import 'package:path/path.dart' as p;





class MusicController extends BaseAudioHandler with ChangeNotifier {
  final AudioPlayer _advancedPlayer = AudioPlayer(
    audioLoadConfiguration: const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        minBufferDuration: Duration(seconds: 60),
        maxBufferDuration: Duration(seconds: 300),
        prioritizeTimeOverSizeThresholds: true,
      ),),
  );
  final StreamController<Duration> _durationController = BehaviorSubject();
  final StreamController<Duration> _bufferController = BehaviorSubject();
  var logger = GetIt.instance<LogHandler>();
  Mappers mapper = Mappers();

  Map<String, dynamic> _playbackContext({Map<String, dynamic>? extra}) {
    return {
      'serverType': serverType,
      'queueIndex': _advancedPlayer.currentIndex,
      'queueLength': playlist.length,
      'currentSongId': currentSource?.tag.id ?? tempId,
      'currentTitle': currentSource?.tag.title ?? tempAlbum,
      ...?extra,
    };
  }

  void _logPlaybackError(
    String summary,
    Object error,
    StackTrace stackTrace, {
    String? source,
    Map<String, dynamic>? context,
  }) {
    logger.logError(
      summary: summary,
      error: error,
      stackTrace: stackTrace,
      source: source,
      context: _playbackContext(extra: context),
    );
  }

  // StreamController<Duration> _bufferedDurationController = BehaviorSubject();
  SongsHelper songsHelper = SongsHelper();
  ArtistsHelper artistsHelper = ArtistsHelper();
  AlbumsHelper albumsHelper = AlbumsHelper();
  ApiHelper apiHelper = ApiHelper();
  String serverType = GetStorage().read('ServerType') ?? "Jellyfin";
  PlaylistsController playlistController = PlaylistsController();
  var playlistItemsControllers = GetIt.instance<PlaylistController>();

  bool _isPlaying = false;

  // List<StreamModel> queue = [];
  int currentStreamIndex = 0;

  // bool get isPlaying => _isPlaying;
  bool? isPlaying;
  String? accessToken;
  bool isCompleted = true;
  String? tempId;
  String? tempArtist;
  String? tempAlbum;
  String? tempPicture;
  bool? tempFavourite = false;
  String? tempCodec;
  String? tempBitrate;
  String? tempBitdepth;
  String? tempSampleRate;
  bool? tempDownloaded;
  String? tempDuration = "00:00";
  bool? isShuffle;
  bool npChange = true;
  IndexedAudioSource? currentSource;
  String baseServerUrl = GetStorage().read('serverUrl') ?? "";
  List<IndexedAudioSource>? currentQueue = [];
  int currentIndexSource = 0;
  String lastUpdateSong = "";
  bool lastUpdateStatus = false;
  List<MediaItem> artistMediaItemList = [];
  List<MediaItem> albumsMediaItemList = [];
  List<MediaItem> playlistMediaItemList = [];
  late IHandler jellyfinHandler;

//android auto menu
  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    // This is where you define your menu structure
    switch (parentMediaId) {
      case AudioService.browsableRootId:
      // Return your main menu items here
        return [
          const MediaItem(
            id: 'songs',
            title: 'Songs',
            playable: false,
          ),
          const MediaItem(
            id: 'artists',
            title: 'Artists',
            playable: false,
          ),
          const MediaItem(
              id: 'albums',
              title: 'Albums',
              playable: false
          ),

        ];
      case 'songs':
        await loadPlaylists();
        return playlistMediaItemList;
      case 'artists':
        await loadArtists();
        return artistMediaItemList;
      case 'albums':
        await loadAlbums();
        return albumsMediaItemList;
      default:
        return [];
    }
  }



  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    // This method is likely to be called by Android Auto
    try {
      final mediaItem = await getMediaItem(mediaId);

      if(mediaItem == null){
        var idAlbumArtist = mediaId.split('|');
        if(idAlbumArtist[0] == "artist"){
          logger.logInfo(
            'Playing artist from Android Auto (fallback)',
            source: 'MusicController.playFromMediaId',
            context: {'mediaId': mediaId, 'artist': idAlbumArtist.length > 1 ? idAlbumArtist[1] : ''},
          );
          await playAllSongsFromArtist(idAlbumArtist[1]);
        }else {
          //play album
          logger.logInfo(
            'Playing album from Android Auto',
            source: 'MusicController.playFromMediaId',
            context: {'mediaId': mediaId},
          );
          await playSongsInAlbum(idAlbumArtist[1], idAlbumArtist[2]);
        }
      }else if(mediaItem.id == "liked_songs"){
        logger.logInfo(
          'Trying to play liked songs from Android Auto',
          source: 'MusicController.playFromMediaId',
        );
        await _autoPlay();
      }else if(mediaItem.id == "most_played") {
        await mostPlayed();
      }else if (mediaItem.id == "playlist") {
        //play playlist
        logger.logInfo(
          'Trying to play playlist from Android Auto: ${mediaItem.title}',
          source: 'MusicController.playFromMediaId',
          context: {'playlistId': mediaItem.title},
        );
        //get playlist songs
        await playSongsInPlaylist(mediaItem.title);
        //play songs
      }else{
        var idAlbumArtist = mediaId.split('|');
        if(idAlbumArtist[0] == "artist"){
          logger.logInfo(
            'Playing artist from Android Auto: ${mediaItem.artist}',
            source: 'MusicController.playFromMediaId',
            context: {'mediaId': mediaId},
          );
          await playAllSongsFromArtist(idAlbumArtist[1]);
        }else {
          //play album
          logger.logInfo(
            'Playing album from Android Auto',
            source: 'MusicController.playFromMediaId',
            context: {'mediaId': mediaId},
          );
          await playSongsInAlbum(mediaItem.artist!, mediaItem.title);
        }

      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't start playback from Android Auto",
        e,
        st,
        source: 'MusicController.playFromMediaId',
        context: {'mediaId': mediaId},
      );
    }
  }

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    // Implement this method to return the MediaItem for a given ID
    try {
      switch (mediaId) {
        case 'songs':
          return const MediaItem(
            id: 'songs',
            title: 'Songs',
            playable: false,
          );
        case 'liked_songs':
          return const MediaItem(
            id: 'liked_songs',
            title: 'Liked Songs',
            playable: true,
          );
        case 'most_played':
          return const MediaItem(
            id: 'most_played',
            title: 'Most Played',
            playable: true,
          );
        default:
          var idAlbumArtist = mediaId.split('|');
          logger.logInfo(
            'Getting media item: $mediaId',
            source: 'MusicController.getMediaItem',
          );
          if(idAlbumArtist[0] == "artist"){
            logger.logInfo(
              'Artist media item: ${idAlbumArtist.length > 1 ? idAlbumArtist[1] : ''}',
              source: 'MusicController.getMediaItem',
            );
            return artistMediaItemList.where((element) => element.id == mediaId).singleOrNull;
          }else if(idAlbumArtist[0] == "album"){
            logger.logInfo(
              'Album media item: ${idAlbumArtist.length > 1 ? idAlbumArtist[1] : ''} - ${idAlbumArtist.length > 2 ? idAlbumArtist[2] : ''}',
              source: 'MusicController.getMediaItem',
            );
            return albumsMediaItemList.where((element) => element.id == mediaId).singleOrNull;
          }else if(idAlbumArtist[0] == "playlist"){
            //get playlist Id
            logger.logInfo(
              'Getting playlist from Android Auto: ${idAlbumArtist.length > 1 ? idAlbumArtist[1] : ''}',
              source: 'MusicController.getMediaItem',
            );
            return MediaItem(id: 'playlist', title: idAlbumArtist[1]);
          }
          return null;
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't resolve the Android Auto media item",
        e,
        st,
        source: 'MusicController.getMediaItem',
        context: {'mediaId': mediaId},
      );
      return null;
    }
  }

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {
      case 'favourite':
        return await updateCurrentSongFavStatus();
      default:
        return super.customAction(name, extras);
    }
  }

  List<LockCachingAudioSource> playlist = [];

  var playlist1 = ConcatenatingAudioSource(
    // Start loading next item just before reaching it
    useLazyPreparation: true,
    // Customise the shuffle algorithm
    //   shuffleOrder: DefaultShuffleOrder(),
    // Specify the playlist items
    children: [
    ],
  );

  int? currentTicks;
  AudioHandler? _audioHandler;

  Future<void>? _audioServiceInitFuture;

  /// Initialises the audio service and registers this handler. Safe to call
  /// multiple times (concurrently or otherwise) — the underlying
  /// [AudioService.init] is only invoked once.
  Future<void> initAudioService() {
    return _audioServiceInitFuture ??= _initAudioService();
  }

  Future<void> _initAudioService() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      _audioHandler = await AudioService.init(
        builder: () => this,
        config: const AudioServiceConfig(
            androidNotificationOngoing: true,
            androidStopForegroundOnPause: true,
            androidNotificationIcon: "drawable/ic_notification",
            androidNotificationChannelName: "Playback",
            androidNotificationChannelId: "com.pansoft.panaudio.channel.audio"
        ),
      );
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't initialise the audio service",
        e,
        st,
        source: 'MusicController.initAudioService',
      );
    }
  }




  MusicController(){
    logger.openBox();
    _loadServerConfig();
    // final _cache = JustAudioCache();

    initAudioService();

    playbackState.add(playbackState.value.copyWith(
      controls: [MediaControl.play],
      processingState: AudioProcessingState.loading,
    ));

    unawaited(_advancedPlayer.setAudioSources(playlist).then<void>((_) {
      // Broadcast that we've finished loading
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.ready,
      ));
    }, onError: (Object e, StackTrace st) {
      _logPlaybackError(
        "Couldn't initialise the audio player",
        e,
        st,
        source: 'MusicController.init',
      );
    }));

    _advancedPlayer.errorStream.listen(
      (event) {
        _logPlaybackError(
          'Audio playback error',
          event,
          StackTrace.current,
          source: 'MusicController.errorStream',
          context: {'errorMessage': event.message},
        );
      },
      onError: (Object e, StackTrace st) {
        _logPlaybackError(
          'Audio playback error stream failed',
          e,
          st,
          source: 'MusicController.errorStream',
        );
      },
    );

    _advancedPlayer.playbackEventStream.listen((event) {}, onError: (Object e, StackTrace st) {
      _logPlaybackError(
        e is PlatformException
            ? "Couldn't continue playback after a platform error"
            : 'Playback event stream error',
        e,
        st,
        source: 'MusicController.playbackEventStream',
      );
      if (e is PlatformException) {
        nextSong();
      }
    });

    _advancedPlayer.playbackEventStream.listen((event) async {
      try {
        final prevState = playbackState.valueOrNull;
        final prevIndex = prevState?.queueIndex;
        final prevItem = mediaItem.valueOrNull;
        final currentState = _transformEvent(event);
        final currentIndex = currentState.queueIndex;




        if (playbackState.valueOrNull != null &&
            playbackState.valueOrNull?.processingState !=
                AudioProcessingState.idle &&
            playbackState.valueOrNull?.processingState !=
                AudioProcessingState.completed) {
        }

        playbackState.add(currentState);

        if (currentIndex != null) {
          final currentItem = _getQueueItem(currentIndex);

          // Differences in queue index or item id are considered track changes
          if (currentIndex != prevIndex || currentItem.id != prevItem?.id) {
            mediaItem.add(currentItem);
            if(serverType == "PanAudio") _startPlaybackProgress();
            //  onTrackChanged(currentItem, currentState, prevItem, prevState);
          }
        }
      } catch (e, st) {
        _logPlaybackError(
          "Couldn't update the playback state",
          e,
          st,
          source: 'MusicController.playbackEventStream',
        );
      }
    });

    _advancedPlayer.positionStream.listen((position) {
      try {
        _durationController.add(position);
        currentTicks = position.inMicroseconds * 10;
        if(serverType == "Subsonic" && position.inSeconds > 40) _playbackPausePlay(false);
      } catch (e, st) {
        _logPlaybackError(
          "Couldn't update the playback position",
          e,
          st,
          source: 'MusicController.positionStream',
        );
      }

    });

    _advancedPlayer.bufferedPositionStream.listen((position){
      try {
        _bufferController.add(position);
      } catch (e, st) {
        _logPlaybackError(
          "Couldn't update the buffered position",
          e,
          st,
          source: 'MusicController.bufferedPositionStream',
        );
      }
    });


    _advancedPlayer.currentIndexStream.listen((event) {
      setUiElements();
      final songId = currentSource?.tag.id;
      if (songId != null) setDownloaded(songId);
      // _updatePlaybackProgress();
     // _startPlaybackProgress();
    });

    _advancedPlayer.playingStream.listen((event){
      setUiElements();
    });





    _advancedPlayer.processingStateStream.listen((event){
      setUiElements();
    });


  }




  MediaItem _getQueueItem(int index) {
    if(playlist.isNotEmpty){
      return playlist[index].tag as MediaItem;
    }
    return const MediaItem(id: "", title: "");
  }


  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_advancedPlayer.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
        MediaControl.custom(androidIcon: 'drawable/${tempFavourite! ? "favourite_border" : "favourite_fill"}', label: tempFavourite! ? "Like" : "Unlike", name: 'favourite')
        //MediaControl.custom(androidIcon: 'favourite', label: 'favourite', name: 'favourite')
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_advancedPlayer.processingState]!,
      playing: _advancedPlayer.playing,
      updatePosition: _advancedPlayer.position,
      bufferedPosition: _advancedPlayer.bufferedPosition,
      speed: _advancedPlayer.speed,
      queueIndex: event.currentIndex,
      shuffleMode: _advancedPlayer.shuffleModeEnabled
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
      repeatMode: AudioServiceRepeatMode.none,
    );

  }


  _playbackPausePlay(bool pause)async{
    try {
      var playbackLog = GetStorage().read('playbackReporting') ?? false;
      if(playbackLog) {
        var userId = await GetStorage().read('userId');
        serverType = GetStorage().read('ServerType') ?? "Jellyfin";

        IHandler jellyfinHandler = GetIt.instance<IHandler>(instanceName: serverType);
        String current = currentSource!.tag.id;
        await jellyfinHandler.updatePlaybackProgress(
            current, userId, pause, currentTicks!);
      }
    } catch (e, st) {
      _logPlaybackError(
        pause
            ? "Couldn't report playback pause to the server"
            : "Couldn't report playback resume to the server",
        e,
        st,
        source: 'MusicController._playbackPausePlay',
        context: {'paused': pause, 'ticks': currentTicks},
      );
    }
  }

  _startPlaybackProgress()async{
    try {
      var playbackLog = GetStorage().read('playbackReporting') ?? false;
      if(playbackLog) {
        var userId = await GetStorage().read('userId') ?? "NoUser";
        String current = currentSource!.tag.id;
        if(current != "TT"){
          await logger.logInfo(
            'Playback logging started for "${currentSource!.tag.title}"',
            source: 'MusicController._startPlaybackProgress',
            context: {'songId': current, 'serverType': serverType},
          );
          await jellyfinHandler.startPlaybackReporting(current, userId);
        }

      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't report playback start to the server",
        e,
        st,
        source: 'MusicController._startPlaybackProgress',
      );
    }
  }

  _updatePlaybackProgress()async{
    try {
      var playbackLog = GetStorage().read('playbackReporting') ?? false;
      if(playbackLog){
        var userId = await GetStorage().read('userId');
        String current = currentSource!.tag.id;


        if(playbackState.valueOrNull?.playing == true && serverType != "PanAudio"){
          if(lastUpdateStatus == false || lastUpdateSong != current){
            lastUpdateStatus = true;
            lastUpdateSong = current;
            await jellyfinHandler.startPlaybackReporting(current, userId);
          }else{
            //update song progress

            await jellyfinHandler.updatePlaybackProgress(current, userId, false, currentTicks!);
          }

        }else if(playbackState.valueOrNull?.playing == false){
          if(lastUpdateStatus == true){
            lastUpdateStatus = false;
            lastUpdateSong = current;
            //await jellyfinHandler.stopPlaybackReporting(current, userId);
            await jellyfinHandler.updatePlaybackProgress(current, userId, true, currentTicks!);
          }

        }

      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't update playback progress on the server",
        e,
        st,
        source: 'MusicController._updatePlaybackProgress',
        context: {'ticks': currentTicks},
      );
    }

  }


  @override
  Future<void> play()async{
    try {
      playbackState.add(playbackState.value.copyWith(
        playing: true,
        controls: [MediaControl.pause],
      ));
      unawaited(_advancedPlayer.play().then<void>((_) {}, onError: (Object e, StackTrace st) {
        _logPlaybackError(
          "Couldn't start audio playback",
          e,
          st,
          source: 'MusicController.play',
        );
      }));
      await _playbackPausePlay(false);
      // await _updatePlaybackProgress();
      // MusicHelper helper = MusicHelper();
      notifyListeners();
      // helper.setUiElements(false);
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't start audio playback",
        e,
        st,
        source: 'MusicController.play',
      );
    }
  }

  @override
  Future<void> pause()async{
    try {
      playbackState.add(playbackState.value.copyWith(
        playing: false,
        controls: [MediaControl.play],
      ));
      unawaited(_advancedPlayer.pause().then<void>((_) {}, onError: (Object e, StackTrace st) {
        _logPlaybackError(
          "Couldn't pause audio playback",
          e,
          st,
          source: 'MusicController.pause',
        );
      }));
      await _playbackPausePlay(true);
      //   await _updatePlaybackProgress();
      notifyListeners();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't pause audio playback",
        e,
        st,
        source: 'MusicController.pause',
      );
    }
  }

  @override
  Future<void> skipToNext()async{
    await nextSong();
    // await _updatePlaybackProgress();
  }

  @override
  Future<void> skipToPrevious()async{
    await previousSong();
    //  await _updatePlaybackProgress();
  }


  Stream<Duration> get durationStream => _durationController.stream;
  Stream<Duration> get bufferStream => _bufferController.stream;

  void setDownloaded(String id)async{
    try {
      var documentsDar = await getApplicationDocumentsDirectory();

      final directory = Directory(p.joinAll([documentsDar.path, 'panaudio/cache/']));
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
      final files = directory.listSync();



      if(files.where((element) => element.path.contains(id)).isNotEmpty){
        await songsHelper.openBox();
        await songsHelper.setDownloaded(id);
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't check whether the song is downloaded",
        e,
        st,
        source: 'MusicController.setDownloaded',
        context: {'songId': id},
      );
    }
  }


  void onInit()async{
    try {
      currentSource = getCurrentSong();
      _loadServerConfig();
      await loadAlbums();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't initialise playback state",
        e,
        st,
        source: 'MusicController.onInit',
      );
    }
  }

  /// (Re)loads the server configuration from storage and resolves the active
  /// server handler. Called from the constructor (so the Android Auto browse
  /// tree works on a cold start) and again from [onInit].
  void _loadServerConfig() {
    try {
      serverType = GetStorage().read('ServerType') ?? "Jellyfin";
      baseServerUrl = GetStorage().read('serverUrl') ?? "";
      jellyfinHandler = GetIt.instance<IHandler>(instanceName: serverType);
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't load the server configuration",
        e,
        st,
        source: 'MusicController._loadServerConfig',
      );
    }
  }

  loadArtists()async{
    try {
      await logger.logInfo(
        'Loading artists for Android Auto',
        source: 'MusicController.loadArtists',
      );
      await artistsHelper.openBox();
      var artistList = artistsHelper.returnFavouriteArtistsByPlayCount();

      artistMediaItemList.clear();
      for(var artist in artistList){
        var pictureUri = Uri.parse("$baseServerUrl/Items/${artist.id}/Images/Primary?fillHeight=480&fillWidth=480&quality=96");
        artistMediaItemList.add(MediaItem(id: 'artist|${artist.name}',title: artist.name, artUri: pictureUri, playable: true));
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't load artists for Android Auto",
        e,
        st,
        source: 'MusicController.loadArtists',
      );
    }

  }

  loadPlaylists()async{
    playlistMediaItemList.clear();
    playlistMediaItemList.add(
        const MediaItem(
          id: 'liked_songs',
          title: 'Liked Songs',
          playable: true,
        ));

    playlistMediaItemList.add(
        const MediaItem(
          id: 'most_played',
          title: 'Most Played',
          playable: true,
        ));

    List<MediaItem> playlistList = [];
    try{
      var playlists = await playlistController.onInit();
      for(var playlist in playlists){
        playlistList.add(MediaItem(id: "playlist|${playlist.id}", title: playlist.name!));
      }
      playlistMediaItemList.addAll(playlistList);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't load playlists for Android Auto",
        e,
        st,
        source: 'MusicController.loadPlaylists',
      );
    }


  }

  loadAlbums()async{
    try {
      await albumsHelper.openBox();
      albumsMediaItemList.clear();
      var albumsList = albumsHelper.returnFavouriteAlbumsByPlayCount();
      for(var album in albumsList){
        albumsMediaItemList.add(MediaItem(id: 'album|${album.artist}|${album.name}',artist: album.artist, title: album.name, artUri: Uri.parse(album.picture), playable: true));
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't load albums for Android Auto",
        e,
        st,
        source: 'MusicController.loadAlbums',
      );
    }
  }

  playSongsInPlaylist(String playlistId)async{
    try{
      var songs = await playlistItemsControllers.getPlaylistData(playlistId);
      var mappedSongs = mapper.returnStreamModelsList(songs);
      await addPlaylistToQueue(mappedSongs);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't play the selected playlist",
        e,
        st,
        source: 'MusicController.playSongsInPlaylist',
        context: {'playlistId': playlistId},
      );
    }

  }

  playSongsInAlbum(String artist, String album)async{
    logger.logInfo(
      'Trying to play album from Android Auto: $album by $artist',
      source: 'MusicController.playSongsInAlbum',
      context: {'artist': artist, 'album': album},
    );

    try{
      await songsHelper.openBox();
      var songs = songsHelper.returnSongsFromAlbum(artist, album);
      List<StreamModel> streamModels = await mapper.convertHiveSongsToStreamModelSongs(songs);
      await addPlaylistToQueue(streamModels);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't play the selected album",
        e,
        st,
        source: 'MusicController.playSongsInAlbum',
        context: {'artist': artist, 'album': album},
      );
    }
  }

  playAllSongsFromArtist(String artist)async{
    logger.logInfo(
      'Trying to play artist: $artist',
      source: 'MusicController.playAllSongsFromArtist',
      context: {'artist': artist},
    );

    try{
      await songsHelper.openBox();
      var songs = songsHelper.returnSongsForArtist(artist);
      List<StreamModel> streamModels = await mapper.convertHiveSongsToStreamModelSongs(songs);
      await addPlaylistToQueue(streamModels);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't play songs by the selected artist",
        e,
        st,
        source: 'MusicController.playAllSongsFromArtist',
        context: {'artist': artist},
      );
    }


  }


  deleteDownloadedSong(String id)async{

  }

  Future<bool> cacheFile({required String url, String? path}) async {
    try {
      var openDir = await getApplicationDocumentsDirectory();
      final dirPath = path ?? openDir.path;
      final storedPath = await IoClient.download(url: url, path: dirPath);
      if (storedPath != null) {
        return true;
      }
      return false;
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't cache the song file",
        e,
        st,
        source: 'MusicController.cacheFile',
        context: {'path': path, 'url': url},
      );
      return false;
    }
  }

  getSongUrl(String id)async{
    var serverType = await GetStorage().read('ServerType') ?? "Jellyfin";
    if(serverType == "Jellyfin"){
      await getToken();
      return "$baseServerUrl/Items/$id/Download?api_key=$accessToken";
      //return "$baseServerUrl/Audio/$id";
    }else if (serverType == "Subsonic"){
      var headers = apiHelper.returnSubsonicHeaders();
      return "$baseServerUrl/rest/stream?id=$id&$headers";
    }else if(serverType == "PanAudio"){
      return "$baseServerUrl/api/audio-stream?songId=$id";
    }
  }

  Future<bool> downloadSong(String id, String codec)async{
    try {
      var documentsDar = await getApplicationDocumentsDirectory();

      baseServerUrl = await GetStorage().read('serverUrl');
      String songUrl = await getSongUrl(id);
      var result = await cacheFile(url: songUrl, path: p.joinAll([documentsDar.path, 'panaudio/cache/', '$id.$codec']));

      if(result){
        setDownloaded(id);
        return true;
      }else{
        return false;
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't download the song",
        e,
        st,
        source: 'MusicController.downloadSong',
        context: {'songId': id, 'codec': codec},
      );
      return false;
    }
  }


  clearCache()async{


  }

  returnPlaylist()async{
    if(_advancedPlayer.audioSource?.sequence == null)return null;

    return _advancedPlayer.audioSource!.sequence;
  }




  void endOfSong() async{
    setUiElements();
  }

  getToken() async{
    accessToken ??= await _getData();
  }

  //the bool is for wether the command comes from the play/pause button or from the queue
  void playPause(bool play, bool ignore) {
    try {
      //_isPlaying = !_isPlaying;
      //AudioSource dd = LockCachingAudioSource(uri)
      if(!ignore){
        if(_advancedPlayer.audioSource == null){
          unawaited(_advancedPlayer.setAudioSources(playlist).then<void>((_) {}, onError: (Object e, StackTrace st) {
            _logPlaybackError(
              "Couldn't load the playback queue",
              e,
              st,
              source: 'MusicController.playPause',
            );
          }));
        }

        isPlaying = _advancedPlayer.playing;
        if(play){
          if(isPlaying!){
            pause();

          }else{
            this.play();
          }
        }else{
          //  _advancedPlayer.stop();
          this.play();
        }
      }
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't toggle playback",
        e,
        st,
        source: 'MusicController.playPause',
      );
    }

  }

  @override
  Future<void> seek(Duration seek)async{
    try {
      await _advancedPlayer.seek(seek, index: _advancedPlayer.currentIndex);
      await _updatePlaybackProgress();
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't seek the current song",
        e,
        st,
        source: 'MusicController.seek',
        context: {'positionMs': seek.inMilliseconds},
      );
    }
  }

  getQueue(){
    currentQueue  = _advancedPlayer.sequenceState?.effectiveSequence;
    //setUiElements();
  }

  Future<void> updateCurrentSongFavStatus()async{
    try {
      final source = _advancedPlayer.sequenceState?.currentSource;
      final tag = source?.tag;
      if (tag == null) return;
      final currentFavourite = tag.extras["favourite"] == true;
      await jellyfinHandler.updateFavouriteStatus(tag.id, !currentFavourite);
      songsHelper.likeSongById(tag.id, !currentFavourite);
      tag.extras["favourite"] = !currentFavourite;
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't update the favourite status",
        e,
        st,
        source: 'MusicController.updateCurrentSongFavStatus',
      );
    }
  }

  setUiElements() async{
    try {
      currentSource = getCurrentSong();
      npChange = !npChange;
      isPlaying = _advancedPlayer.playing;
      await Future.delayed(const Duration(milliseconds: 60));
      playbackState;
      notifyListeners();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't update the playback controls",
        e,
        st,
        source: 'MusicController.setUiElements',
      );
    }
  }

  mostPlayed()async{
    try{
      await songsHelper.openBox();
      var songsRaw = await songsHelper.returnMostPlayedSongs();
      var songs = await mapper.convertHiveSongsToStreamModelSongs(songsRaw);
      await addPlaylistToQueue(songs);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't start playing the most played songs",
        e,
        st,
        source: 'MusicController.mostPlayed',
      );
    }
  }

  autoPlay()async{
    await _autoPlay();
  }

  _autoPlay()async{

    try{
      await songsHelper.openBox();
      var songsRaw = await songsHelper.returnFavouriteSongs();
      var songs = await mapper.convertHiveSongsToStreamModelSongs(songsRaw);
      await addPlaylistToQueue(songs);
    }catch(e, st){
      _logPlaybackError(
        "Couldn't start playing liked songs",
        e,
        st,
        source: 'MusicController._autoPlay',
      );
    }

  }


  //play
  resume() async {
    try {
      await getToken();
      baseServerUrl = GetStorage().read('serverUrl');

      String baseUrl = await getSongUrl(tempId!);
      List<String> timeParts = tempDuration!.split(':');

      var documentsDar = await getApplicationDocumentsDirectory();

      LockCachingAudioSource source = LockCachingAudioSource(Uri.parse(baseUrl),
          cacheFile: File(p.joinAll([documentsDar.path, 'panaudio/cache/', '$tempId.$tempCodec'])),
          tag: MediaItem(
            // Specify a unique ID for each media item:
            id: tempId!,
            // Metadata to display in the notification:
            album: tempArtist ?? "",
            title: tempAlbum ?? "",
            extras: {"favourite": tempFavourite ?? false,
              "bitrate": tempBitrate ?? "",
              "bitdepth": tempBitdepth ?? "",
              "samplerate": tempSampleRate ?? "",
              "codec": tempCodec ?? "",
              "downloaded": tempDownloaded ?? false,
              "pictureUrl": tempPicture ?? ""
            },
            artUri: Uri.parse(tempPicture!),
            duration: durationParser(tempDuration!),
          ));

      List<LockCachingAudioSource> list = [];
      list.add(source);
      playlist.addAll(list);
      if(playlist.isNotEmpty){
        var countPlaylist = playlist.length;
        //_advancedPlayer.dynamicSet(url: baseUrl);

        await _advancedPlayer.setAudioSources(list, initialIndex: countPlaylist-1);
        await playlistPlay();
        await _updatePlaybackProgress();

      }else{
        playPause(false, false);
      }

      playPause(false,true);

    } on PlayerException catch (e, st) {
      _logPlaybackError(
        "Couldn't start playing the song",
        e,
        st,
        source: 'MusicController.resume',
        context: {'songId': tempId, 'title': tempAlbum, 'artist': tempArtist},
      );
    } on PlayerInterruptedException catch (e, st) {
      _logPlaybackError(
        'Playback was interrupted while starting the song',
        e,
        st,
        source: 'MusicController.resume',
        context: {'songId': tempId, 'title': tempAlbum, 'artist': tempArtist},
      );
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't start playing the song",
        e,
        st,
        source: 'MusicController.resume',
        context: {'songId': tempId, 'title': tempAlbum, 'artist': tempArtist},
      );
    }

  }





  IndexedAudioSource? getCurrentSong(){
    try {
      Uri artUri;
      try {
        artUri = Uri.parse(tempPicture ?? 'https://error.com');
      } catch (_) {
        artUri = Uri.parse('https://error.com');
      }
      IndexedAudioSource ss = AudioSource.uri(
        Uri.parse("www.test.com"),
        tag: MediaItem(
          // Specify a unique ID for each media item:
          id: "TT",
          // Metadata to display in the notification:
          album: tempArtist ?? "",
          title: tempAlbum ?? "",
          duration: const Duration(seconds: 0),
          displayDescription: tempPicture ??  ("error"),
          extras: {'favourite': tempFavourite ?? false,
            "bitrate": "",
            "bitdepth": "",
            "samplerate": "",
            "codec": "",
            "downloaded": false,
            "pictureUrl": ""
          },
          artUri: artUri,
        ),
      );


      return _advancedPlayer.sequenceState?.currentSource ?? ss;
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't resolve the current song",
        e,
        st,
        source: 'MusicController.getCurrentSong',
      );
      return null;
    }

  }


  previousSong() async{
    try {
      await _advancedPlayer.seekToPrevious();
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't go to the previous song",
        e,
        st,
        source: 'MusicController.previousSong',
      );
    }

  }

  void seekSong(int index) async{
    try {
      if(!_advancedPlayer.playing){
        unawaited(_advancedPlayer.play().then<void>((_) {}, onError: (Object e, StackTrace st) {
          _logPlaybackError(
            "Couldn't start playback after selecting a song",
            e,
            st,
            source: 'MusicController.seekSong',
          );
        }));
        await _advancedPlayer.seek(Duration.zero, index: index);
      }else{
        await _advancedPlayer.seek(Duration.zero, index: index);
      }
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't play the selected song from the queue",
        e,
        st,
        source: 'MusicController.seekSong',
        context: {'queueIndex': index},
      );
    }

  }

  nextSong() async{
    try {
      if(_advancedPlayer.currentIndex == (currentQueue!.length - 1) && GetStorage().read('autoPlay')){
        await _autoPlay();
      }else{
        await _advancedPlayer.seekToNext();
      }

      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't go to the next song",
        e,
        st,
        source: 'MusicController.nextSong',
      );
    }
  }

  void addNextInQueue(StreamModel value){
    // queue.insert(1, value);
    setUiElements();
  }

  void addToQueue(StreamModel value){

    tempId = value.id;
    tempAlbum = value.title;
    tempArtist = value.composer;
    tempPicture = value.picture;
    tempFavourite = value.isFavourite;
    tempDuration = value.long;
    tempCodec = value.codec;
    tempBitdepth = value.bitdepth.toString();
    tempBitrate = value.bitrate.toString();
    tempSampleRate = value.samplerate.toString();
    tempDownloaded = value.downloaded;

    _addSongToQueue(value);
  }

  _addSongToQueue(StreamModel stream)async{
    try {
      var documentsDar = await getApplicationDocumentsDirectory();
      String pictureUrl = stream.picture!;
      String id = stream.id!;
      String codec = stream.codec!;
      //   String baseUrl = "$baseServerUrl/Items/$id/Download?api_key=$accessToken";
      String baseUrl = await getSongUrl(id);

      LockCachingAudioSource source = LockCachingAudioSource(Uri.parse(baseUrl),
        cacheFile: File(p.joinAll([documentsDar.path, 'panaudio/cache/', '$id.$codec'])),
        tag: MediaItem(
          // Specify a unique ID for each media item:
          id: stream.id!,
          // Metadata to display in the notification:
          album: stream.composer ?? "Error",
          title: stream.title ?? "Error",
          extras: {
            "favourite": stream.isFavourite,
            "bitrate": stream.bitrate.toString(),
            "bitdepth": stream.bitdepth.toString(),
            "samplerate": stream.samplerate.toString(),
            "codec": stream.codec,
            "downloaded": stream.downloaded,
            "pictureUrl": pictureUrl
          },
          duration: durationParser(stream.long!),
          artUri: Uri.parse(pictureUrl),
        ),);

      playlist.add(source);
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't add the song to the queue",
        e,
        st,
        source: 'MusicController._addSongToQueue',
        context: {
          'songId': stream.id,
          'title': stream.title,
          'artist': stream.composer,
          'codec': stream.codec,
          'length': stream.long,
        },
      );
    }
  }


  void playSong(StreamModel value)async{
    try {
      if(playlist.length == 0){
        tempId = value.id;
        tempAlbum = value.title;
        tempArtist = value.composer;
        tempPicture = value.picture;
        tempFavourite = value.isFavourite;
        tempDuration = value.long;
        tempCodec = value.codec;
        tempBitdepth = value.bitdepth.toString();
        tempBitrate = value.bitrate.toString();
        tempSampleRate = value.samplerate.toString();
        tempDownloaded = value.downloaded;
        await resume();
      }else{
        var documentsDar = await getApplicationDocumentsDirectory();
        String pictureUrl = value.picture!;
        String id = value.id!;
        //   String baseUrl = "$baseServerUrl/Items/$id/Download?api_key=$accessToken";
        String baseUrl = await getSongUrl(id);
        List<String> timeParts = value.long!.split(':');
        LockCachingAudioSource source = LockCachingAudioSource(Uri.parse(baseUrl),
          cacheFile: File(p.joinAll([documentsDar.path, 'panaudio/cache/', '$id.$tempCodec'])),
          tag: MediaItem(
            // Specify a unique ID for each media item:
            id: value.id!,
            // Metadata to display in the notification:
            album: value.composer ?? "Error",
            title: value.title ?? "Error",
            extras: {
              "favourite": value.isFavourite,
              "bitrate": value.bitrate.toString(),
              "bitdepth": value.bitdepth.toString(),
              "samplerate": value.samplerate.toString(),
              "codec": value.codec,
              "downloaded": value.downloaded,

            },
            duration: durationParser(value.long!),
            artUri: Uri.parse(pictureUrl),
          ),);

        int indexVal = _advancedPlayer.currentIndex!+1;
        playlist.insert(indexVal, source);
        setUiElements();
        notifyListeners();
      }
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't play the selected song",
        e,
        st,
        source: 'MusicController.playSong',
        context: {
          'songId': value.id,
          'title': value.title,
          'artist': value.composer,
          'codec': value.codec,
          'length': value.long,
        },
      );
    }


  }

  void clearQueue(){
    playlist.clear();
    setUiElements();
    //  queue.clear();
  }

  playlistPlay()async{
    try {
      unawaited(_advancedPlayer.play().then<void>((_) {}, onError: (Object e, StackTrace st) {
        _logPlaybackError(
          "Couldn't start playlist playback",
          e,
          st,
          source: 'MusicController.playlistPlay',
        );
      }));
      await _updatePlaybackProgress();
      isPlaying = _advancedPlayer.playing;
      getQueue();
      notifyListeners();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't start playlist playback",
        e,
        st,
        source: 'MusicController.playlistPlay',
      );
    }
  }

  durationParser(String long){
    Duration duration;

    if(long.contains(':')){
      List<String> timeParts = long.split(':');
      duration = Duration(minutes: int.parse(timeParts[0]), seconds: int.parse(timeParts[1]));
    }else{
      duration = Duration(seconds: int.parse(long));
    }

    return duration;
  }

  addPlaylistToQueue(List<StreamModel> listOfStreams, {int index = 0}) async{
    StreamModel? streamBeingProcessed;
    try {
      clearQueue();
      var documentsDar = await getApplicationDocumentsDirectory();
      List<LockCachingAudioSource> sourceList = [];

      if(accessToken == null){
        await getToken();
      }

      for(var stream in listOfStreams){
        streamBeingProcessed = stream;
        String pictureUrl = stream.picture!;
        String id = stream.id!;
        String codec = stream.codec!;
        //    String baseUrl = "$baseServerUrl/Audio/$id/stream";
        String baseUrl = await getSongUrl(id);
        //  String baseUrl = "$baseServerUrl/Items/$id/Download?api_key=$accessToken";


      CacheHelper cacheHelper = CacheHelper();


        LockCachingAudioSource source = LockCachingAudioSource(Uri.parse(baseUrl),
          cacheFile: File(p.joinAll([documentsDar.path, 'panaudio/cache/', '$id.$codec'])),
          tag: MediaItem(
            // Specify a unique ID for each media item:
            id: stream.id!,
            // Metadata to display in the notification:
            album: stream.composer ?? "Error",
            title: stream.title ?? "Error",
            extras: {
              "favourite": stream.isFavourite,
              "bitrate": stream.bitrate.toString(),
              "bitdepth": stream.bitdepth.toString(),
              "samplerate": stream.samplerate.toString(),
              "codec": stream.codec,
              "downloaded": stream.downloaded,
              "pictureUrl": pictureUrl,
            },

          //  duration: Duration(seconds: int.parse(stream.long!)),
            duration: durationParser(stream.long!),
            artUri: await cacheHelper.getCachedImage(pictureUrl) ?? Uri.parse(pictureUrl)

          ),);

        sourceList.add(source);
//duration: Duration(minutes: int.parse(timeParts[0]), seconds: int.parse(timeParts[1])),
      }
      playlist.addAll(sourceList);
      unawaited(_advancedPlayer
          .setAudioSources(playlist, initialIndex: index, initialPosition: Duration.zero)
          .then<void>((_) {}, onError: (Object e, StackTrace st) {
        _logPlaybackError(
          "Couldn't load the playback queue",
          e,
          st,
          source: 'MusicController.addPlaylistToQueue',
          context: {
            'songId': streamBeingProcessed?.id,
            'title': streamBeingProcessed?.title,
          },
        );
      }));

      if(_isPlaying == false){
        _isPlaying = !_isPlaying;
        setUiElements();
      }
      currentSource = getCurrentSong();
      await playlistPlay();
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't start playing the selected songs",
        e,
        st,
        source: 'MusicController.addPlaylistToQueue',
        context: {
          'songId': streamBeingProcessed?.id,
          'title': streamBeingProcessed?.title,
          'artist': streamBeingProcessed?.composer,
          'requestedIndex': index,
          'requestedCount': listOfStreams.length,
        },
      );
    }
  }

  void shuffleQueue()async{
    try {
      playlist.shuffle();
      setUiElements();
    } catch (e, st) {
      _logPlaybackError(
        "Couldn't shuffle the queue",
        e,
        st,
        source: 'MusicController.shuffleQueue',
      );
    }

  }


  _getData() async {
    return GetStorage().read('accessToken');
  }

}