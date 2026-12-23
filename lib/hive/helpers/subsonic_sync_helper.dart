
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/handlers/subsonic_handler.dart';
import 'package:jel_music/hive/helpers/albums_hive_helper.dart';
import 'package:jel_music/hive/helpers/artists_hive_helper.dart';
import 'package:jel_music/hive/helpers/isynchelper.dart';
import 'package:jel_music/hive/helpers/songs_hive_helper.dart';

class SubsonicSyncHelper implements ISyncHelper{

  SongsHelper songsHelper = SongsHelper();
  AlbumsHelper albumsHelper = AlbumsHelper();
  ArtistsHelper artistsHelper = ArtistsHelper();
  SubsonicHandler subsonicHandler = SubsonicHandler();
  LogHandler logger = LogHandler();
  bool _syncInProgress = false;

  @override
  runSync(bool check)async{
    if (_syncInProgress) {
      await logger.logInfo(
        'Sync is already in progress; ignoring duplicate request',
        source: 'SubsonicSyncHelper.runSync',
      );
      return;
    }
    _syncInProgress = true;
    try {
      await songsHelper.openBox();
      await albumsHelper.openBox();
      await artistsHelper.openBox();

      var artists = await subsonicHandler.getArtists();
      for(var artist in artists){
        try{
          var artistExists =  artistsHelper.returnArtist(artist.name);
          if(artistExists == null){
            await artistsHelper.addArtistToBox(artist);
          }

        }catch(e, st){
          await logger.logError(
            summary: "Couldn't save an artist during Subsonic sync",
            error: e,
            stackTrace: st,
            source: 'SubsonicSyncHelper.runSync',
            context: {'artist': artist.name, 'artistId': artist.id},
          );
        }

        await syncAlbumsForArtist(artist.id);
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't sync the music library with Subsonic",
        error: e,
        stackTrace: st,
        source: 'SubsonicSyncHelper.runSync',
      );
    } finally {
      _syncInProgress = false;
    }
  }

  syncAlbumsForArtist(id)async{
    var albums = await subsonicHandler.getAlbumsForArtist(id);
    for(var album in albums){
      try{
        var albumExists =  albumsHelper.returnAlbum(album.artist!, album.name);
        if(albumExists == null){
          await albumsHelper.addAlbumToBox(album);
        }

      }catch(e, st){
        await logger.logError(
          summary: "Couldn't save an album during Subsonic sync",
          error: e,
          stackTrace: st,
          source: 'SubsonicSyncHelper.syncAlbumsForArtist',
          context: {'album': album.name, 'albumId': album.id},
        );
      }

      await syncSongsForAlbum(album.id);
    }
  }

  syncSongsForAlbum(id)async{
    var songs = await subsonicHandler.getSongsForAlbum(id);
    for(var song in songs){
      try{
        var songExists = songsHelper.returnSongById(song.id);
        if(songExists.name == "ERROR" && songExists.artist == "ERROR"){
          await songsHelper.addSongToBox(song);
        }else if(songExists.playCount != song.playCount){
          songExists.playCount = song.playCount;
          await songsHelper.updateSong(songExists);
        }

      }catch(e, st){
        await logger.logError(
          summary: "Couldn't save a song during Subsonic sync",
          error: e,
          stackTrace: st,
          source: 'SubsonicSyncHelper.syncSongsForAlbum',
          context: {'song': song.name, 'songId': song.id},
        );

      }

    }
  }


  @override
  clearSongs() async{
    // TODO: implement clearSongs
    await songsHelper.clearSongs();
    await albumsHelper.clearAlbums();
    await artistsHelper.clearArtists();
  }

  @override
  openBox() async{
    // TODO: implement openBox
    await songsHelper.openBox();
    await albumsHelper.openBox();
    await artistsHelper.openBox();
  }

  @override
  scan() async{
    await subsonicHandler.scan();
  }

}