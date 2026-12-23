import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/models/playlists.dart';

class PlaylistsController{

  var playlistsList = <Playlists>[];
  String serverType = "";


  late IHandler handler;
  LogHandler logger = LogHandler();

  clearList(){
    playlistsList.clear();
  }

  Future<List<Playlists>> onInit() async {
    serverType = GetStorage().read('ServerType') ?? "Jellyfin";
    handler = GetIt.instance<IHandler>(instanceName: serverType);
    try {
     // await artistHelper.openBox();
      clearList();
      playlistsList = await handler.returnPlaylists();
      return playlistsList;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load playlists",
        error: error,
        stackTrace: st,
        source: 'PlaylistsController.onInit',
        context: {'serverType': serverType},
      );
      rethrow;
    }
  }

  createPlaylist(String playlistName)async{
    try {
      await handler.createPlaylist(playlistName);
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't create the playlist",
        error: e,
        stackTrace: st,
        source: 'PlaylistsController.createPlaylist',
        context: {'playlistName': playlistName, 'serverType': serverType},
      );
    }
  }

  Future<List<Playlists>> getPlaylists()async{
    try {
      // await artistHelper.openBox();
      clearList();

      playlistsList = await handler.returnPlaylists();
      return playlistsList;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load playlists",
        error: error,
        stackTrace: st,
        source: 'PlaylistsController.getPlaylists',
        context: {'serverType': serverType},
      );
      rethrow;
    }
  }

}