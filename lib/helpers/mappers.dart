import 'package:get_storage/get_storage.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/apihelper.dart';
import 'package:jel_music/helpers/conversions.dart';
import 'package:jel_music/models/album.dart';
import 'package:jel_music/models/playback_artists.dart';
import 'package:jel_music/models/playback_days.dart';
import 'package:jel_music/models/playback_history.dart';
import 'package:jel_music/models/playback_songs_monthly.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stream.dart';

import '../hive/helpers/songs_hive_helper.dart';

class Mappers{

    Conversions conversions = Conversions();
    String baseServerUrl = "";
    String serverType = "";
    ApiHelper apiHelper = ApiHelper();
    late SongsHelper songsHelper = SongsHelper();
    LogHandler logger = LogHandler();

    GetStorage _storage() {
      final storage = GetStorage();
      // GetStorage starts its async init in the constructor; in unit tests
      // without a Flutter binding that init fails, so swallow it here.
      storage.initStorage.catchError((_) => false).ignore();
      return storage;
    }

    getValues(){
      final storage = _storage();
      baseServerUrl = storage.read('serverUrl') ?? "ERROR";
      serverType = storage.read('ServerType') ?? "Jellyfin";
    }

    List<PlaybackHistory> convertRawToPlaybackHistory(dynamic raw){
      List<PlaybackHistory> list = [];
      for(var data in raw){
        var rr = PlaybackHistory(SongId: data["songId"], PlaybackStart: DateTime.parse(data["playbackStart"]), Seconds: data["seconds"]);
        list.add(rr);
      }
      return list;
    }

    List<PlaybackHistory> convertRawToPlaybackHistoryJellyfin(dynamic raw){
      List<PlaybackHistory> list = [];
      for(var data in raw["results"]){
       // var song = songsHelper.returnSongById(data[3]);
        var rr = PlaybackHistory(SongId: data[3], PlaybackStart: DateTime.parse(data[1]), Seconds: int.parse(data[9]));
        list.add(rr);
      }
      return list;
    }


    List<PlaybackArtists> convertRawToPlaybackArtists(dynamic raw){
      List<PlaybackArtists> returnList = [];
      for(var data in raw){
        returnList.add(PlaybackArtists(artistId: data["artistId"], artistName: data["artistName"], playCount: data['playCount'], totalSeconds: data['totalSeconds']));
      }
      return returnList;
    }

    List<PlaybackDays> convertRawToPlaybackDays(dynamic raw){
      List<PlaybackDays> returnList = [];
      for(var data in raw){
        returnList.add(PlaybackDays(Day: DateTime.parse(data["day"]), TotalSeconds: data["totalSeconds"]));
      }
      return returnList;
    }

    List<PlaybackDays> convertRawToPlaybackDaysJellyfin(dynamic raw, DateTime startDate, DateTime endDate) {
      final List<PlaybackDays> returnList = [];
      final results = raw is Map && raw["results"] is List
          ? raw["results"] as List
          : const <dynamic>[];

      try {
        for (final data in results) {
          final parsed = _parsePlaybackDayRow(data);
          if (parsed != null) returnList.add(parsed);
        }
      } catch (e, st) {
        logger.logWarning(
          summary: "Couldn't parse part of the playback history response",
          error: e,
          stackTrace: st,
          source: 'Mappers.convertRawToPlaybackDaysJellyfin',
        );
      }

      final hasPlayCount = returnList.any((day) => day.PlayCount != null);

      // If we have less than 7 days, fill in the missing ones
      if (returnList.length < 7) {
        final existingByDay = <String, PlaybackDays>{};
        for (final data in results) {
          final parsed = _parsePlaybackDayRow(data);
          if (parsed?.Day != null) {
            existingByDay[_playbackDayKey(parsed!.Day!)] = parsed;
          }
        }

        final allDates = _generateDateRange(startDate, endDate);
        returnList.clear();

        for (final date in allDates) {
          final existingData = existingByDay[_playbackDayKey(date)];
          returnList.add(PlaybackDays(
            Day: date,
            TotalSeconds: existingData?.TotalSeconds ?? 0,
            PlayCount: existingData?.PlayCount ?? (hasPlayCount ? 0 : null),
          ));
        }
      }

      return returnList;
    }

    PlaybackDays? _parsePlaybackDayRow(dynamic data) {
      dynamic dayRaw;
      dynamic totalRaw;
      dynamic countRaw;

      if (data is Map) {
        dayRaw = data["day"] ?? data["PlayDate"];
        totalRaw = data["totalSeconds"] ?? data["TotalDuration"];
        countRaw = data["PlayCount"] ?? data["playCount"];
      } else if (data is List && data.isNotEmpty) {
        dayRaw = data[0];
        if (data.length > 1) countRaw = data[1];
        if (data.length > 2) totalRaw = data[2];
      } else {
        return null;
      }

      final day = dayRaw is DateTime
          ? dayRaw
          : DateTime.tryParse('${dayRaw ?? ''}');
      if (day == null) return null;

      return PlaybackDays(
        Day: day,
        TotalSeconds: _parsePlaybackInt(totalRaw) ?? 0,
        PlayCount: _parsePlaybackInt(countRaw),
      );
    }

    int? _parsePlaybackInt(dynamic value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) return int.tryParse(value.trim());
      return null;
    }

    String _playbackDayKey(DateTime date) {
      return '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
    }

// Helper function to generate all dates in a range
  List<DateTime> _generateDateRange(DateTime startDate, DateTime endDate) {
    final startUtc = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final endUtc = DateTime.utc(endDate.year, endDate.month, endDate.day);
    final days = endUtc.difference(startUtc).inDays + 1;
    if (days <= 0) return const [];
    return List.generate(
      days,
      (i) => DateTime(startDate.year, startDate.month, startDate.day + i),
    );
  }

    Future<List<PlaybackSongsMonthlyModel>> convertRawToPlaybackSongsMonthly(dynamic raw)async{
      List<PlaybackSongsMonthlyModel> returnList = [];
      await songsHelper.openBox();
      for(var data in raw){
        var song = songsHelper.returnSongById(data["songId"]);
       var artUri = getImageUrl(song.albumId);
        returnList.add(PlaybackSongsMonthlyModel(SongTitle: song.name, ArtistId: song.artistId,Album: song.album ,AlbumId: song.albumId,Artist: song.artist,SongId: data["songId"],TotalCount: data["playbackCount"],TotalSeconds: data["totalSeconds"], ArtUri: artUri));
      }
      return returnList;
    }

    Future<List<PlaybackSongsMonthlyModel>> convertRawToPlaybackSongsMonthlyJellyfin(dynamic raw)async{
      List<PlaybackSongsMonthlyModel> returnList = [];
      await songsHelper.openBox();
      for(var data in raw["results"]){
        var song = songsHelper.returnSongById(data[2]);
        var artUri = getImageUrl(song.albumId);
        returnList.add(PlaybackSongsMonthlyModel(SongTitle: song.name, ArtistId: song.artistId,Album: song.album ,AlbumId: song.albumId,Artist: song.artist,SongId: data[2],TotalCount: int.parse(data[5]),TotalSeconds: int.parse(data[6]), ArtUri: artUri));
      }
    //  returnList.sort((a,b) => a.TotalCount!.compareTo(b.TotalCount!));
      return returnList;
    }

    convertHiveSongToModelSong(dynamic song){
      getValues();
      String imgUrl = "";
      String songId = song.albumId;
      if(serverType == "Jellyfin"){
        imgUrl = "$baseServerUrl/Items/$songId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      }else if (serverType == "PanAudio"){
        imgUrl = "$baseServerUrl/api/albumArt?albumId=${song.albumId}";
      }else if(serverType =="Subsonic"){
        imgUrl = "$baseServerUrl/rest/getCoverArt?id=${song.albumId}&${apiHelper.returnSubsonicHeaders()}";
      }

      return ModelSongs(id: song.id, trackNumber: song.index, artistId: song.artistId, title: song.name,
          artist: song.artist, albumPicture: imgUrl, album: song.album, albumId: song.albumId, length: song.length,
          favourite: song.favourite, discNumber: song.discIndex, downloaded: song.downloaded, codec: song.codec,
          bitrate: song.bitrate, bitdepth: song.bitdepth, samplerate: song.samplerate
      );

    }

    Future<List<ModelSongs>> convertHiveSongsToModelSongs(dynamic songsRaw)async{
      getValues();
      List<ModelSongs> songsList = [];
      for(var song in songsRaw){
        String songId = song.albumId;
        String imgUrl = "";
        if(serverType == "Jellyfin"){
          imgUrl = "$baseServerUrl/Items/$songId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
        }else if (serverType == "PanAudio"){
          imgUrl = "$baseServerUrl/api/albumArt?albumId=${song.albumId}";
        }else if(serverType =="Subsonic"){
          imgUrl = "$baseServerUrl/rest/getCoverArt?id=${song.albumId}&${apiHelper.returnSubsonicHeaders()}";
        }


        songsList.add(ModelSongs(id: song.id, trackNumber: song.index, artistId: song.artistId, title: song.name,
            artist: song.artist, albumPicture: imgUrl, album: song.album, albumId: song.albumId, length: song.length,
            favourite: song.favourite, discNumber: song.discIndex, downloaded: song.downloaded, codec: song.codec,
            bitrate: song.bitrate, bitdepth: song.bitdepth, samplerate: song.samplerate
        ));
      }
      songsList.sort((a, b) {
        // First compare discNumber
        int discComparison = a.discNumber!.compareTo(b.discNumber ?? 0);

        // If discNumber is the same, then compare trackNumber
        if (discComparison == 0) {
          return a.trackNumber!.compareTo(b.trackNumber ?? 0);
        } else {
          return discComparison;
        }
      });

      return songsList;
    }

    String getImageUrl(String albumId){
      getValues();
      if(serverType == "Jellyfin"){
        return "$baseServerUrl/Items/$albumId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";

      }else if (serverType == "PanAudio"){
        return "$baseServerUrl/api/albumArt?albumId=$albumId";
      }else if(serverType =="Subsonic"){
        return "$baseServerUrl/rest/getCoverArt?id=$albumId&${apiHelper.returnSubsonicHeaders()}";
      }

      return "";
    }

    String getArtistImageUrl(String? artistId) {
      getValues();
      final id = artistId?.trim() ?? "";
      if (id.isEmpty) return "";
      if (serverType == "Jellyfin") {
        return "$baseServerUrl/Items/$id/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      } else if (serverType == "PanAudio") {
        return "$baseServerUrl/api/artistArt?artistId=$id";
      }
      return "";
    }

    List<StreamModel> returnStreamModelsList(List<ModelSongs> songs){
      List<StreamModel> returnList = [];
      for(var song in songs){
        returnList.add(returnStreamModel(song));
      }
      return returnList;
    }


  StreamModel returnStreamModel(ModelSongs song){
    return StreamModel(id: song.id, composer: song.artist, music: song.id, picture: song.albumPicture, title: song.title, long: song.length, isFavourite: song.favourite, discNumber: song.discNumber, downloaded: song.downloaded, codec: song.codec, bitrate: song.bitrate, bitdepth: song.bitdepth, samplerate: song.samplerate);
  }

    Future<List<StreamModel>> convertHiveSongsToStreamModelSongs(dynamic songsRaw)async{
      getValues();
      List<StreamModel> songsList = [];
      for(var song in songsRaw){
        String songId = song.albumId;
        var imgUrl = getImageUrl(song.albumId);
       // var imgUrl = "$baseServerUrl/Items/$songId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";

        songsList.add(StreamModel(id: song.id, composer: song.artist, music: song.id, picture: imgUrl, title: song.name, long: song.length, isFavourite: song.favourite, discNumber: song.discIndex, downloaded: song.downloaded, codec: song.codec, bitrate: song.bitrate, bitdepth: song.bitdepth, samplerate: song.samplerate));

      }
      songsList.shuffle();
      return songsList;
    }

  
  Future<List<ModelSongs>> mapListSongsFromRaw(dynamic songs)async{
    getValues();
    List<ModelSongs> songsList = [];
      for(var song in songs){
      String songId = song.albumId;
      var imgUrl = getImageUrl(song.albumId);
    //  var imgUrl = "$baseServerUrl/Items/$songId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      try{
        songsList.add(ModelSongs(id: song.id, trackNumber: song.index, artistId: song.artistId, title: song.name,
        artist: song.artist, albumPicture: imgUrl, album: song.album, albumId: song.albumId, length: song.length,
         favourite: song.favourite, codec: song.codec, bitdepth: song.bitdepth, bitrate: song.bitrate, samplerate: song.samplerate,
         downloaded: song.downloaded, playCount: song.playCount));
      }catch(e, st){
        logger.logError(
          summary: "Couldn't load a song from local storage",
          error: e,
          stackTrace: st,
          source: 'Mappers.mapListSongsFromRaw',
          context: {'title': song.name, 'artist': song.artist},
        );
      }
    } 
    return songsList;
  }

  Future<List<Album>> mapAlbumFromRaw(dynamic albums)async{
    getValues();
    List<Album> albumsList = [];
    for(var album in albums["Items"]){
          String albumId = album["Id"];
        //  Albums? albumGot = albumHelper.returnAlbum(artist, title);
      var imgUrl = "$baseServerUrl/Items/$albumId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      albumsList.add(Album(id: album["Id"], title: album["Name"],artist: album["AlbumArtist"], year: album["ProductionYear"] ?? 1900, picture: imgUrl));
  
    }
    return albumsList;
  }

  Future<List<ModelSongs>> mapSongFromRaw(dynamic songs) async {
    getValues();
    List<ModelSongs> songsList = [];
    Conversions conversions = Conversions();
     String baseServerUrl = GetStorage().read('serverUrl') ?? "ERROR";
    
    for(var song in songs){
      try {
        //var songId = song["Id"];
        var albumImgId = song["AlbumId"];
        var imgUrl = "$baseServerUrl/Items/$albumImgId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";

         var codec = song["MediaStreams"][0]["Codec"];
        codec = conversions.codecCleanup(codec.toUpperCase());



        var bitrate = song["MediaStreams"][0]["BitRate"]~/1000;
        var bitdepth = song["MediaStreams"][0]["BitDepth"];
        var samplerate = song["MediaStreams"][0]["SampleRate"]/1000;
          songsList.add(ModelSongs(id: song["Id"], title: song["Name"], artist: song["ArtistItems"][0]["Name"],
           artistId: song["ArtistItems"][0]["Id"], album: song["Album"], albumId: song["AlbumId"], 
           trackNumber: song["IndexNumber"] ?? 0, length: conversions.returnTicksToTimestampString(song["RunTimeTicks"] ?? 0),
            favourite: song["UserData"]["IsFavorite"], discNumber: song["ParentIndexNumber"] ?? 1,
            codec: codec, bitrate: "$bitrate kpbs", bitdepth: "$bitdepth bit",
            samplerate: "$samplerate kHz", albumPicture: imgUrl));
      } catch (e, st) {
        logger.logError(
          summary: "Couldn't load a song returned by the server",
          error: e,
          stackTrace: st,
          source: 'Mappers.mapSongFromRaw',
          context: {'songId': song["Id"], 'title': song["Name"]},
        );
      }
     }
     
     return songsList;
  }
}