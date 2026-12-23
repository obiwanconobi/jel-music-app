import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/datetime_extensions.dart';

class PanaudioRepo{

  String baseServerUrl = "";
  var logger = GetIt.instance<LogHandler>();

  createPlaylist(String playlistName)async{
    try {
      String url = "$baseServerUrl/api/playlist?playlistName=$playlistName";
      http.Response res = await http.put(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
      await logger.logError(
        summary: "Couldn't create the playlist on PanAudio",
        details: 'HTTP ${res.statusCode}',
        source: 'PanaudioRepo.createPlaylist',
        context: {'playlistName': playlistName},
      );
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't create the playlist on PanAudio",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.createPlaylist',
        context: {'playlistName': playlistName},
      );
    }
  }

  getPlaybackForDay(DateTime day)async{
    baseServerUrl = GetStorage().read('serverUrl');
    try {

      var date = day.formatDate();

      String url = "$baseServerUrl/api/playback/playbackday?day=$date";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
      await logger.logError(
        summary: "Couldn't load the playback history for the day",
        details: 'HTTP ${res.statusCode}',
        source: 'PanaudioRepo.getPlaybackForDay',
        context: {'day': date},
      );
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't load the playback history for the day",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.getPlaybackForDay',
        context: {'day': day.toIso8601String()},
      );
    }
  }

  Future<void> scan() async {
    baseServerUrl = GetStorage().read('serverUrl') ?? "";
    final uri = Uri.tryParse("$baseServerUrl/sync/all");
    if (uri == null) return;

    // Send-and-forget: PanAudio runs the scan asynchronously. Waiting for the
    // response can end in a connection abort even though the scan succeeded.
    final client = http.Client();
    unawaited(
      client
          .get(uri)
          .timeout(const Duration(seconds: 5))
          .then<void>((_) {}, onError: (_) {})
          .whenComplete(client.close),
    );
  }

  getPlaybackArtists(DateTime inOldDate, DateTime inCurDate)async{
    baseServerUrl = GetStorage().read('serverUrl');
    try {

      var curDate = inCurDate.formatDate();
      var oldDate = inOldDate.formatDate();
      String url = "$baseServerUrl/api/playback/historyartists?startDate=$oldDate&endDate=$curDate";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  getPlaybackSongsMonthly(DateTime inOldDate, DateTime inCurDate)async{
    baseServerUrl = GetStorage().read('serverUrl');
    try {

      var curDate = inCurDate.formatDate();
      var oldDate = inOldDate.formatDate();
      String url = "$baseServerUrl/api/playback/historyByDate?startDate=$oldDate&endDate=$curDate";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }


  getPlaybackDays(DateTime inOldDate, DateTime inCurDate)async{
    baseServerUrl = GetStorage().read('serverUrl');
    try {

      var curDate = inCurDate.formatDate();
      var oldDate = inOldDate.formatDate();
      String url = "$baseServerUrl/api/playback/historydays?startDate=$oldDate&endDate=$curDate";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  tryGetArt(String artist, String album)async{
    baseServerUrl = GetStorage().read('serverUrl');
    try {
      String url = "$baseServerUrl/setalbumpicture?artistName=$artist&albumName=$album";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  getFavouriteAlbums()async{
    baseServerUrl = await GetStorage().read('serverUrl');
    try {
      String url = "$baseServerUrl/api/favourite-albums";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
      await logger.logError(
        summary: "Couldn't load favourite albums from PanAudio",
        details: 'HTTP ${res.statusCode}',
        source: 'PanaudioRepo.getFavouriteAlbums',
      );
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't load favourite albums from PanAudio",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.getFavouriteAlbums',
      );
    }
  }
  getFavouriteArtists()async{
    baseServerUrl = await GetStorage().read('serverUrl');
    try {
      String url = "$baseServerUrl/api/favourite-artists";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
      await logger.logError(
        summary: "Couldn't load favourite artists from PanAudio",
        details: 'HTTP ${res.statusCode}',
        source: 'PanaudioRepo.getFavouriteArtists',
      );
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't load favourite artists from PanAudio",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.getFavouriteArtists',
      );
    }
  }

  getLatestAlbums()async{
    baseServerUrl = await GetStorage().read('serverUrl');
    try {
      String url = "$baseServerUrl/api/recent-released-albums";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  getAlbumById(String albumId)async{
    baseServerUrl = await GetStorage().read('serverUrl');
    try {
      String url = "$baseServerUrl/api/songs";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  getSongsDataRaw() async{
    baseServerUrl = await GetStorage().read('serverUrl') ?? "";
    final uri = Uri.parse("$baseServerUrl/api/songs");
    const maxAttempts = 2;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        http.Response res = await http.get(uri);
        if (res.statusCode == 200) {
          return json.decode(res.body);
        }
        if (attempt == maxAttempts) {
          throw http.ClientException('HTTP ${res.statusCode} from $uri', uri);
        }
      } catch (e) {
        if (attempt == maxAttempts) rethrow;
        await Future.delayed(Duration(seconds: attempt));
      }
    }
  }

  uploadArt(String albumId, File image)async{
    String url = "$baseServerUrl/api/upload-album?albumId=$albumId";
    var request = http.MultipartRequest(
        'POST',
        Uri.parse(url)
    );
    try {
      request.files.add(await http.MultipartFile.fromPath('file', image.path));
      var response = await request.send();
      if (response.statusCode != 200) {
        await logger.logError(
          summary: "Couldn't upload the album artwork",
          details: 'HTTP ${response.statusCode}',
          source: 'PanaudioRepo.uploadArt',
          context: {'albumId': albumId},
        );
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't upload the album artwork",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.uploadArt',
        context: {'albumId': albumId},
      );
    }
  }

  deleteSongFromPlaylist(String playlistId, String songId)async{
    String url = "$baseServerUrl/api/deleteSong?playlistId=$playlistId&songId=$songId";
    http.Response res = await http.put(Uri.parse(url));
    if (res.statusCode == 200) {
      return true;
    }
  }

  addSongToPlaylist(String playlistId, String songId)async{
    String url = "$baseServerUrl/api/addSong?playlistId=$playlistId&songId=$songId";
    http.Response res = await http.put(Uri.parse(url));
    if (res.statusCode == 200) {
      return true;
    }
  }

  getPlaylists()async{
    try {
    //  var requestHeaders = await apiHelper.returnJellyfinHeaders();
      String url = "$baseServerUrl/api/playlists";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  getPlaylistSongs(String playlistId)async{
    try {
     // var requestHeaders = await apiHelper.returnJellyfinHeaders();
      String url = "$baseServerUrl/api/playlist?playlistId=$playlistId";
      http.Response res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        return json.decode(res.body);
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<void> updateFavouriteStatus(String input, bool current) async {

   // String itemId = '${input.substring(0, 8)}-${input.substring(8, 12)}-${input.substring(12, 16)}-${input.substring(16, 20)}-${input.substring(20)}';
  //  var requestHeaders = await apiHelper.returnJellyfinHeaders();
    String url = "$baseServerUrl/api/favourite?songId=$input&favourite=$current";

    http.Response res = await http.post(Uri.parse(url));
    if (res.statusCode == 200) {

    }

  }

  Future<void> updateFavouriteAlbumStatus(String input, bool current) async {

    // String itemId = '${input.substring(0, 8)}-${input.substring(8, 12)}-${input.substring(12, 16)}-${input.substring(16, 20)}-${input.substring(20)}';
    //  var requestHeaders = await apiHelper.returnJellyfinHeaders();
    String url = "$baseServerUrl/api/favourite-album?albumId=$input&favourite=$current";

    http.Response res = await http.post(Uri.parse(url));
    if (res.statusCode == 200) {
      return json.decode(res.body);
    }

  }



  Future<void> updateFavouriteArtistStatus(String input, bool current) async {

    // String itemId = '${input.substring(0, 8)}-${input.substring(8, 12)}-${input.substring(12, 16)}-${input.substring(16, 20)}-${input.substring(20)}';
    //  var requestHeaders = await apiHelper.returnJellyfinHeaders();
    String url = "$baseServerUrl/api/favourite-artist?artistId=$input&favourite=$current";

    http.Response res = await http.post(Uri.parse(url));
    if (res.statusCode == 200) {
      return json.decode(res.body);
    }else{

    }

  }

  startPlaybackReporting(String songId)async{
    String url = "$baseServerUrl/api/playback/start?songId=$songId";
    try {
      http.Response res = await http.put(Uri.parse(url));
      if (res.statusCode == 200) {
        await logger.logInfo(
          'Playback logged on PanAudio for song $songId',
          source: 'PanaudioRepo.startPlaybackReporting',
          context: {'songId': songId},
        );
       // return json.decode(res.body);
      }else{
        await logger.logError(
          summary: "Couldn't report playback to PanAudio",
          details: 'HTTP ${res.statusCode}',
          source: 'PanaudioRepo.startPlaybackReporting',
          context: {'songId': songId},
        );
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't report playback to PanAudio",
        error: e,
        stackTrace: st,
        source: 'PanaudioRepo.startPlaybackReporting',
        context: {'songId': songId},
      );
    }
  }
}