import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/hive/helpers/songs_hive_helper.dart';
import 'package:jel_music/models/songs.dart';

class MostPlayedSongsArtistController{

  var songs = <ModelSongs>[];
  Mappers mapper = Mappers();
  SongsHelper  songsHelper = SongsHelper();
  LogHandler logger = LogHandler();
  String? artistName;
  Future<List<ModelSongs>> onInit() async {
    try {
      songs = await fetchSongs();
      return songs;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load the most played songs for this artist",
        error: error,
        stackTrace: st,
        source: 'MostPlayedSongsArtistController.onInit',
        context: {'artist': artistName},
      );
      rethrow; // Rethrow the error if necessary
    }
  }

  mapSongsToStreamModels(List<ModelSongs> songs){
    return mapper.returnStreamModelsList(songs);
  }

  _getMostPlayedSongsFromBox()async{
    await songsHelper.openBox();
    return await songsHelper.returnMostPlayedSongsArtist(artistName ?? "");
  }

  Future<List<ModelSongs>> fetchSongs() async{
    var songsRaw = await _getMostPlayedSongsFromBox();
    var songsList = await mapper.mapListSongsFromRaw(songsRaw);
    //  songsList.shuffle();
    return songsList;
  }

}