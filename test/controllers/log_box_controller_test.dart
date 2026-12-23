import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:jel_music/controllers/log_box_controller.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/hive/classes/log.dart';

void main() {
  late Directory tempDir;
  late LogBoxController controller;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('panaudio_log_box_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(4)) {
      Hive.registerAdapter(LogAdapter());
    }
    GetIt.I.registerSingleton<LogHandler>(LogHandler());
  });

  setUp(() async {
    final logger = GetIt.I<LogHandler>();
    await logger.clearLogs();
    controller = LogBoxController();
  });

  tearDownAll(() async {
    await GetIt.I.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('filters errors and info logs separately', () async {
    final logger = GetIt.I<LogHandler>();
    await logger.logInfo('Sync complete');
    await logger.logError(summary: 'Playback failed');

    final errors = await controller.filterByErrors();
    final logs = await controller.filterByLogs();

    expect(errors.map((e) => e.logMessage), ['Playback failed']);
    expect(logs.map((e) => e.logMessage), ['Sync complete']);
  });

  test('clearLogs removes all entries', () async {
    final logger = GetIt.I<LogHandler>();
    await logger.logError(summary: 'Playback failed');

    await controller.clearLogs();

    expect(await controller.onInit(), isEmpty);
  });
}
