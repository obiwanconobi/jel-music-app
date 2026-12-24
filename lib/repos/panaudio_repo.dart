import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/datetime_extensions.dart';
import 'package:jel_music/services/playback_stats_source.dart';

class PanaudioRepo implements PlaybackStatsApi{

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

  @override
  Future<dynamic> getPlaybackForDay(DateTime day) {
    return _getPlaybackJson(
      '/api/playback/playbackday',
      query: {'day': day.formatDateJellyfinQuery()},
      source: 'PanaudioRepo.getPlaybackForDay',
      summary: "Couldn't load the playback history for the day",
    );
  }

  Future<dynamic> _getPlaybackJson(
    String path, {
    Map<String, String>? query,
    required String source,
    required String summary,
  }) async {
    baseServerUrl = GetStorage().read('serverUrl') ?? "";
    final parsedUri = Uri.parse("$baseServerUrl$path");
    final uri = query == null || query.isEmpty
        ? parsedUri
        : parsedUri.replace(queryParameters: query);
    final context = <String, dynamic>{'url': uri.toString()};
    if (query != null) context.addAll(query);

    late final http.Response res;
    try {
      res = await http.get(uri).timeout(const Duration(seconds: 15));
    } catch (e, st) {
      await logger.logError(
        summary: summary,
        error: e,
        stackTrace: st,
        source: source,
        context: context,
      );
      rethrow;
    }

    if (res.statusCode == 200) {
      try {
        return json.decode(res.body);
      } catch (e, st) {
        await logger.logError(
          summary: summary,
          error: e,
          stackTrace: st,
          source: source,
          context: context,
        );
        rethrow;
      }
    }

    await logger.logError(
      summary: summary,
      details: 'HTTP ${res.statusCode}',
      source: source,
      context: context,
    );
    throw http.ClientException('HTTP ${res.statusCode} from $uri', uri);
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

  @override
  Future<dynamic> getPlaybackArtists(DateTime inOldDate, DateTime inCurDate) {
    return _getPlaybackJson(
      '/api/playback/historyartists',
      query: {
        'startDate': inOldDate.formatDateJellyfinQuery(),
        'endDate': inCurDate.formatDateJellyfinQuery(),
      },
      source: 'PanaudioRepo.getPlaybackArtists',
      summary: "Couldn't load playback artists from PanAudio",
    );
  }

  @override
  Future<dynamic> getPlaybackSongsMonthly(
      DateTime inOldDate, DateTime inCurDate) {
    return _getPlaybackJson(
      '/api/playback/historyByDate',
      query: {
        'startDate': inOldDate.formatDateJellyfinQuery(),
        'endDate': inCurDate.formatDateJellyfinQuery(),
      },
      source: 'PanaudioRepo.getPlaybackSongsMonthly',
      summary: "Couldn't load playback songs from PanAudio",
    );
  }

  @override
  Future<dynamic> getPlaybackDays(DateTime inOldDate, DateTime inCurDate) {
    return _getPlaybackJson(
      '/api/playback/historydays',
      query: {
        'startDate': inOldDate.formatDateJellyfinQuery(),
        'endDate': inCurDate.formatDateJellyfinQuery(),
      },
      source: 'PanaudioRepo.getPlaybackDays',
      summary: "Couldn't load playback history by day",
    );
  }

  @override
  Future<dynamic> getPlaybackAllTime() {
    return _getPlaybackJson(
      '/api/playback/history',
      source: 'PanaudioRepo.getPlaybackAllTime',
      summary: "Couldn't load all-time playback history",
    );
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