import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/handlers/lrclib_handler.dart';

class LyricsPageController{
  LrclibHandler handler = LrclibHandler();
  LogHandler logger = LogHandler();
  String artist = "";
  String track = "";
  Future<String> onInit() async {
    try {
      var value = await handler.getLyrics(artist,track);
      if(value == null) return "No Lyrics Available";
     // return new Map<value["syncedLyrics"], "Synced">;
      return value["syncedLyrics"] ?? value["plainLyrics"];
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load lyrics for the current song",
        error: error,
        stackTrace: st,
        source: 'LyricsPageController.onInit',
        context: {'artist': artist, 'track': track},
      );
      rethrow; // Rethrow the error if necessary
    }
  }


}