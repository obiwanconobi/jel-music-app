import 'dart:io';

import 'package:get_it/get_it.dart';
import 'package:jel_music/handlers/logger_handler.dart';
import 'package:jel_music/models/log.dart';

class LogBoxController {
  List<LogModel> fullLogModels = [];
  List<LogModel> logModels = [];
  var logger = GetIt.instance<LogHandler>();

  Future<List<LogModel>> onInit() async {
    logModels = await logger.listFromLog();
    fullLogModels = logModels.toList();
    return logModels;
  }

  Future<List<LogModel>> filterByErrors() async {
    final logs = await onInit();
    return logs.where((element) => element.logType == LogTypes.error).toList();
  }

  Future<List<LogModel>> filterByLogs() async {
    final logs = await onInit();
    return logs.where((element) => element.logType == LogTypes.log).toList();
  }

  Future<void> clearLogs() async {
    await logger.clearLogs();
    fullLogModels.clear();
    logModels.clear();
  }

  Future<File> exportLogs() async {
    final logs = await onInit();
    return logger.exportLogsToFile(logs: logs);
  }
}
