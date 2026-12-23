import 'dart:convert';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:jel_music/controllers/api_controller.dart';
import 'package:jel_music/handlers/ihandler.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/apihelper.dart';
import 'package:jel_music/hive/classes/albums.dart';
import 'package:jel_music/hive/helpers/albums_hive_helper.dart';
import 'package:jel_music/hive/helpers/artists_hive_helper.dart';
import 'package:jel_music/hive/helpers/songs_hive_helper.dart';
import 'package:jel_music/models/album.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/models/artist.dart';

class AlbumController {
    var albums = <Album>[];
    String? artistId;
    final int currentArtistIndex = 0;
    String? albumId;
    late Artists artistInfo = Artists();
    ApiHelper apiHelper = ApiHelper();
    String baseServerUrl = "";
   // ApiController apiController = ApiController();
    var apiController = GetIt.instance<ApiController>();
    AlbumsHelper albumHelper = AlbumsHelper();
    ArtistsHelper artistsHelper = ArtistsHelper();
    SongsHelper songsHelper = SongsHelper();
    late IHandler jellyfinHandler;
    LogHandler logger = LogHandler();

     Future<List<Album>> onInit() async {
       String serverType = GetStorage().read('ServerType') ?? "Jellyfin";
       jellyfinHandler = GetIt.instance<IHandler>(instanceName: serverType);
    try {
      setServerUrl();
      await albumHelper.openBox();
      albums =  _getAlbumsFromBox(artistId!);
      return albums;
    } catch (error, st) {
      await logger.logError(
        summary: "Couldn't load albums for this artist",
        error: error,
        stackTrace: st,
        source: 'AlbumController.onInit',
        context: {'artistId': artistId},
      );
      rethrow; // Rethrow the error if necessary
    }
  }

  deleteArtist()async{

       await songsHelper.openBox();
      await artistsHelper.openBox();
      await albumHelper.openBox();
    var artistRaw = artistsHelper.returnArtist(artistId!);

    var albums = albumHelper.returnAlbumsForArtistId(artistRaw!.id);
    List<String> songsToDelete = [];
    for(var alb in albums){
      var songs = songsHelper.returnSongsFromAlbum(alb.artist!, alb.name);
      for(var song in songs){
        songsToDelete.add(song.id);
      }
    }

    for(var son in songsToDelete){
      songsHelper.deleteSong(son);
    }

    for(var alb in albums){
      albumHelper.deleteAlbum(alb.artist!, alb.name);
    }

    artistsHelper.deleteArtist(artistId!);


  }

  setServerUrl(){
       baseServerUrl = GetStorage().read('serverUrl');
  }

  playAllSongsFromArtist()async{

  }

  Future<Artists> getArtistInfo()async{
    setServerUrl();
     await artistsHelper.openBox();
     String artistIds = "";
     var artistRaw = artistsHelper.returnArtist(artistId!);

     artistInfo.id = artistRaw!.id;
     artistIds = artistRaw.id;
     artistInfo.name = artistRaw.name;
    var pictureUrl = "$baseServerUrl/Items/$artistIds/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
         
     artistInfo.picture = pictureUrl;
     artistInfo.favourite = artistRaw.favourite;
     artistInfo.overview = artistRaw.overview;
     return artistInfo;
  }

  toggleArtistFavourite(String itemId, bool current)async{
    try {
      var serverType = GetStorage().read('ServerType') ?? "Jellyfin";
      if(serverType == "Jellyfin"){
        jellyfinHandler.updateFavouriteStatus(itemId, !current);
      }else if(serverType == "PanAudio" || serverType == "Subsonic"){
        jellyfinHandler.updateFavouriteArtist(itemId, !current);
      }
      artistsHelper.openBox();
      artistsHelper.updateFavouriteStatus(itemId);
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't update the favourite status for this artist",
        error: e,
        stackTrace: st,
        source: 'AlbumController.toggleArtistFavourite',
        context: {'artistId': itemId},
      );
    }
  }

  Future<List<Album>> returnSimilar()async{
    setServerUrl();
    String serverType = GetStorage().read('ServerType') ?? "Jellyfin";
    if(serverType == "PanAudio" || serverType == "Subsonic")return [];
    if (artistId == null || albumId == null) return [];
    await albumHelper.openBox();
    var album = albumHelper.returnAlbum(artistId!, albumId!);
    if (album == null) return [];
    
    var albumsRaw = await apiController.getSimilarItems(album.id);
    var items = albumsRaw?["Items"];
    if (items is! List) return [];
    //Future<List<Album>> returnList;
    List<Album> albumsList = [];
    for(var album in items){
          String albumId = album["Id"];
        //  Albums? albumGot = albumHelper.returnAlbum(artist, title);
      var imgUrl = "$baseServerUrl/Items/$albumId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      albumsList.add(Album(id: album["Id"], title: album["Name"],artist: album["AlbumArtist"], year: album["ProductionYear"] ?? 1900, picture: imgUrl));
  
    }
    return albumsList;

  }


  List<Album> _getAlbumsFromBox(String artistIdVal){
    setServerUrl();
      List<Albums> albumsRaw = [];
      albumsRaw = albumHelper.returnAlbumsForArtist(artistIdVal);
     
      List<Album> albumsList = [];
      for(var album in albumsRaw){
        albumsList.add(Album(id: album.id, title: album.name,artist: album.artist, year: int.parse(album.year!), picture: album.picture));
      }

      albumsList.sort((a, b) => a.year!.compareTo(b.year!));
      return albumsList;
  }

   _getAlbumData(String artistIdVal) async{
     setServerUrl();
      try {

        String artistId = artistIdVal;
        var userId =await  GetStorage().read('userId');
          var requestHeaders = await apiHelper.returnJellyfinHeaders();
      String url = "$baseServerUrl/Users/$userId/Items?recursive=true&includeItemTypes=MusicAlbum&artistIds=$artistId&videoTypes=&enableTotalRecordCount=true&enableImages=true";
      http.Response res = await http.get(Uri.parse(url), headers: requestHeaders);
      if (res.statusCode == 200) {
        return json.decode(res.body);
      //  var test = (result as List).map((e) => DailyModel.fromJson(e)).toList();
      //  _isLoading = false;
       // setState(() {});
      }
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't fetch albums from the server",
        error: e,
        stackTrace: st,
        source: 'AlbumController._getAlbumData',
        context: {'artistId': artistIdVal},
      );
      rethrow;
    }
   }

  Future<List<Album>> fetchAlbums(String artistId) async{
    setServerUrl();
    var albumsRaw = await _getAlbumData(artistId);

    List<Album> albumsList = [];

    for(var album in albumsRaw["Items"]){
      String albumId = album["Id"];
      var imgUrl = "$baseServerUrl/Items/$albumId/Images/Primary?fillHeight=480&fillWidth=480&quality=96";
      albumsList.add(Album(id: album["Id"], title: album["Name"],artist: album["AlbumArtist"], year: album["ProductionYear"] ?? 1900, picture: imgUrl));
    }

    return albumsList;
  }


}
