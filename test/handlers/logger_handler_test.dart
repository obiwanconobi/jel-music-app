import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/hive/classes/log.dart';
import 'package:jel_music/models/log.dart';

void main() {
  late Directory tempDir;
  final logger = LogHandler();

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('panaudio_hive_logs_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(LogAdapter());
    }
    await logger.openBox();
  });

  setUp(() async {
    await logger.clearLogs();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('logError stores a brief summary plus details, stack trace and context',
      () async {
    await logger.logError(
      summary: "Couldn't play the selected songs",
      error: StateError('queue failed'),
      stackTrace: StackTrace.current,
      source: 'MusicController.addPlaylistToQueue',
      context: {'songId': 'song-1', 'serverType': 'Jellyfin'},
    );

    final logs = await logger.listFromLog();
    expect(logs, hasLength(1));

    final log = logs.single;
    expect(log.logType, 'Error');
    expect(log.logMessage, "Couldn't play the selected songs");
    expect(log.logDetails, contains('StateError: Bad state: queue failed'));
    expect(log.logStackTrace, contains('logger_handler_test.dart'));
    expect(log.logSource, 'MusicController.addPlaylistToQueue');
    expect(log.logContext, contains('"songId":"song-1"'));
  });

  test('sanitizes secret values before storing details and context', () async {
    await logger.logError(
      summary: 'Request failed',
      details: 'GET https://host/Download?api_key=TOPSECRET',
      source: 'Test',
      context: {'url': 'https://host/rest/stream?p=TOPSECRETPASSWORD'},
    );

    final log = (await logger.listFromLog()).single;
    expect(log.logDetails, isNot(contains('TOPSECRET')));
    expect(log.logDetails, contains('api_key=***'));
    expect(log.logContext, isNot(contains('TOPSECRETPASSWORD')));
    expect(log.logContext, contains('p=***'));
  });

  test('normalizes legacy log type names and returns newest logs first',
      () async {
    await logger.addToLog(LogModel(
      logType: 'ERROR',
      logMessage: 'legacy error',
      logDateTime: DateTime(2026, 1, 1, 10),
    ));
    await logger.addToLog(LogModel(
      logType: 'INFO',
      logMessage: 'newer info',
      logDateTime: DateTime(2026, 1, 1, 11),
    ));

    final logs = await logger.listFromLog();
    expect(logs.map((e) => e.logType).toList(), ['Log', 'Error']);
    expect(logs.first.logMessage, 'newer info');
  });

  test('logInfo stores a log entry with optional source and context', () async {
    await logger.logInfo(
      'Playback started',
      source: 'MusicController.play',
      context: {'songId': 'song-2'},
    );

    final log = (await logger.listFromLog()).single;
    expect(log.logType, 'Log');
    expect(log.logMessage, 'Playback started');
    expect(log.logSource, 'MusicController.play');
    expect(log.logContext, contains('"songId":"song-2"'));
  });
}
