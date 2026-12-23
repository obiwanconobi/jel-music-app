import 'dart:convert';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:get_storage/get_storage.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/helpers/androidid.dart';
import 'package:jel_music/helpers/apihelper.dart';


class ApiController{
  ApiHelper apiHelper = ApiHelper();
  AndroidId androidId = const AndroidId();
   var logger = GetIt.instance<LogHandler>();
    String uuid = "";
   ApiController(){
      getUuid();
   }

   getUuid()async{
     uuid = await androidId.getDeviceId();
   }

  login() async {
    try {
      var username = GetStorage().read('username');
      var password = GetStorage().read('password');
      var baseServerUrl = GetStorage().read('serverUrl');


      //var deviceId = await const AndroidId().getDeviceId();
      String deviceId = "PanAudio_$uuid";
      GetStorage().write('deviceId', deviceId);
      String loginBody = '{"Username": "$username","Pw": "$password"}';

      Map<String, String> requestHeaders = {
        'Content-type': 'application/json',
        'X-Emby-Authorization': 'MediaBrowser Client="Panaudio",Device="Mobile",DeviceId="$deviceId", Version="10.8.13"'
      };
      String url = "$baseServerUrl/Users/AuthenticateByName";

      http.Response res = await http.post(Uri.parse(url), headers: requestHeaders, body: loginBody);

      if (res.statusCode == 200) {
        await GetStorage().write('accessToken', json.decode(res.body)["AccessToken"]);
        await logger.logInfo(
          'Login successful',
          source: 'ApiController.login',
        );

      } else {
        await logger.logError(
          summary: "Couldn't log in to the server",
          details: 'HTTP ${res.statusCode} from $baseServerUrl/Users/AuthenticateByName',
          source: 'ApiController.login',
        );
      }

    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't log in to the server",
        error: e,
        stackTrace: st,
        source: 'ApiController.login',
      );
    }
  }

  getUser()async{
  
    var baseServerUrl = await GetStorage().read('serverUrl');
    var accessToken = await GetStorage().read('accessToken');
   // var deviceId = GetStorage().read('deviceId');
    String deviceId = "PanAudio_$uuid";
        try {

           //var requestHeaders = apiHelper.returnJellyfinHeaders();
               Map<String, String> requestHeaders = {
              'Content-type': 'application/json',
              'X-MediaBrowser-Token': '$accessToken',
              'X-Emby-Authorization': 'MediaBrowser Client="Jellyfin Web",Device="Chrome",DeviceId="$deviceId",Version="10.8.13"'
            };
          String url = "$baseServerUrl/Users/me";
          http.Response res = await http.get(Uri.parse(url), headers: requestHeaders);
          if (res.statusCode == 200) {
            return json.decode(res.body);
          }
        } catch (e, st) {
          await logger.logError(
            summary: "Couldn't load the user details from the server",
            error: e,
            stackTrace: st,
            source: 'ApiController.getUser',
          );
          rethrow;
        }
  }

  getSimilarItems(String itemId)async{
      var accessToken = await GetStorage().read('accessToken');
      var baseServerUrl = await GetStorage().read('serverUrl');
        try {
          var requestHeaders = await apiHelper.returnJellyfinHeaders();
          String url = "$baseServerUrl/Items/$itemId/Similar?limit=10";
          http.Response res = await http.get(Uri.parse(url), headers: requestHeaders);
          if (res.statusCode == 200) {
            return json.decode(res.body);
          }
        } catch (e, st) {
          await logger.logError(
            summary: "Couldn't load similar items from the server",
            error: e,
            stackTrace: st,
            source: 'ApiController.getSimilarItems',
            context: {'itemId': itemId},
          );
          rethrow;
        }
  }

}