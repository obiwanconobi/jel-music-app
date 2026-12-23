import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/models/songs.dart';

class PlaylistController{

  var playlistList = <ModelSongs>[];
  String playlistId = "";
  var serverType = GetStorage().read('ServerType') ?? "Jellyfin";
  late IHandler handler;
  LogHandler logger = LogHandler();
  PlaylistController();


  clearList(){
    playlistList.clear();
  }

  Future<List<ModelSongs>> onInit() async {
    serverType = GetStorage().read('ServerType') ?? "Jellyfin";
    handler = GetIt.instance<IHandler>(instanceName: serverType);
    try {
      clearList();
      playlistList = await handler.returnSongsFromPlaylist(playlistId);
      return playlistList;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load songs in this playlist",
        error: error,
        stackTrace: st,
        source: 'PlaylistController.onInit',
        context: {'playlistId': playlistId},
      );
      rethrow;
    }
  }

  Future<List<ModelSongs>> getPlaylistData(String playlistId)async{
    serverType = GetStorage().read('ServerType') ?? "Jellyfin";
    handler = GetIt.instance<IHandler>(instanceName: serverType);
    try {
      clearList();
      playlistList = await handler.returnSongsFromPlaylist(playlistId);
      return playlistList;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load songs in this playlist",
        error: error,
        stackTrace: st,
        source: 'PlaylistController.getPlaylistData',
        context: {'playlistId': playlistId},
      );
      rethrow;
    }
  }

  Future<void> deleteSongFromPlaylist(String songId, String playlistId)async{
    await handler.deleteSongFromPlaylist(songId, playlistId);
  }

}