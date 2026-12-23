import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:jel_music/handlers/logger_handler.dart';

class IoClient {

  static Future<String?> download(
      {required String url, required String path}) async {
    final logger = LogHandler();
    try {
      final res = await http.get(
        Uri.parse(url),
      );
      if (res.statusCode == 200) {
        final bytes = res.bodyBytes;
        final file = File(path);
        await file.writeAsBytes(bytes);
        return path;
      } else {
        await logger.logError(
          summary: "Couldn't download the song file",
          details: 'HTTP ${res.statusCode}',
          source: 'IoClient.download',
          context: {'url': url, 'path': path},
        );
        return null;
      }
    } on IOException catch (e, st) {
      await logger.logError(
        summary: 'Network error while downloading the song file',
        error: e,
        stackTrace: st,
        source: 'IoClient.download',
        context: {'url': url, 'path': path},
      );
      return null;
    } catch (e, st) {
      await logger.logError(
        summary: "Couldn't download the song file",
        error: e,
        stackTrace: st,
        source: 'IoClient.download',
        context: {'url': url, 'path': path},
      );
      return null;
    }
  }
}
