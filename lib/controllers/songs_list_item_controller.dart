import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/hive/helpers/songs_hive_helper.dart';

class SongsListItemController{

  String baseServerUrl = "";
  late IHandler jellyfinHandler;
  String serverType = "";
  SongsHelper songsHelper = SongsHelper();
  LogHandler logger = LogHandler();
  bool _initialised = false;

  onInit() async{
    if (_initialised) return;
    try {
      baseServerUrl = GetStorage().read('serverUrl') ?? "ERROR";
      serverType = GetStorage().read('ServerType') ?? "Jellyfin";
      jellyfinHandler = GetIt.instance<IHandler>(instanceName: serverType);
      _initialised = true;
      // songs = await fetchSongs(albumId!);

    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't initialise the song list item",
        error: error,
        stackTrace: st,
        source: 'SongsListItemController.onInit',
      );
      rethrow; // Rethrow the error if necessary
    }
  }

  toggleFavouriteSong(String itemId, bool current)async{
    try{
      await jellyfinHandler.updateFavouriteStatus(itemId, current);
    }catch(e, st){
      await logger.logError(
        summary: "Couldn't update the favourite status for this song",
        error: e,
        stackTrace: st,
        source: 'SongsListItemController.toggleFavouriteSong',
        context: {'songId': itemId},
      );
    }

  }

  Future<bool> addSongToPlaylist(String songId, String playlistId)async{
    try {
      await onInit();
      return await jellyfinHandler.addSongToPlaylist(songId, playlistId) ?? false;
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't add the song to the playlist",
        error: e,
        stackTrace: st,
        source: 'SongsListItemController.addSongToPlaylist',
        context: {'songId': songId, 'playlistId': playlistId},
      );
      return false;
    }
  }
  favouriteSong(String songId, String artist, String title, bool current)async{
    try {
      await onInit();
      await songsHelper.openBox();

      if(current){
        //unfavourite
        await toggleFavouriteSong(songId, false);
        await songsHelper.likeSong(artist, title, false);
        //updateSong(index, true);
      }else{
        //favourite
        await toggleFavouriteSong(songId, true);
        await songsHelper.likeSong(artist, title, true);
        //updateSong(index, false);
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't update the favourite status for this song",
        error: e,
        stackTrace: st,
        source: 'SongsListItemController.favouriteSong',
        context: {'songId': songId, 'artist': artist, 'title': title},
      );
    }
  }
}