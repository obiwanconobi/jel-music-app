import 'dart:convert';
import 'dart:io';

import 'package:jel_music/helpers/conversions.dart';
import 'package:jel_music/helpers/log_formatter.dart';
import 'package:jel_music/hive/helpers/log_hive_helper.dart';
import 'package:jel_music/models/log.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class LogTypes {
  static const String error = 'Error';
  static const String warning = 'Warning';
  static const String log = 'Log';
}

class LogHandler {
  factory LogHandler() => _instance;

  LogHandler._();

  static final LogHandler _instance = LogHandler._();

  LogHelper logHelper = LogHelper();
  Conversions conversions = Conversions();
  final Uuid _uuid = const Uuid();

  Future<void> openBox() async {
    try {
      await logHelper.openBox();
    } catch (_) {
      // Logging must never take down the app or block startup.
    }
  }

  Future<void> clearLogs() async {
    try {
      await openBox();
      await logHelper.clearLog();
    } catch (_) {
      // Ignore logging storage failures.
    }
  }

  Future<List<LogModel>> listFromLog() async {
    try {
      await openBox();
      final logs = logHelper.listFromLog();
      return logs.map((log) {
        final model = conversions.returnLogModelFromLog(log);
        model.logType = normalizeLogType(model.logType);
        return model;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static String normalizeLogType(String? type) {
    final value = (type ?? '').trim().toLowerCase();
    if (value == 'error' || value == 'err' || value == 'fatal') {
      return LogTypes.error;
    }
    if (value == 'warning' || value == 'warn') {
      return LogTypes.warning;
    }
    if (value.isEmpty) return LogTypes.log;
    if (value == 'log' ||
        value == 'info' ||
        value == 'debug' ||
        value == 'trace') {
      return LogTypes.log;
    }
    return type!.trim();
  }

  String? _encodeContext(Map<String, dynamic>? context) {
    if (context == null || context.isEmpty) return null;
    try {
      return jsonEncode(context);
    } catch (_) {
      try {
        return jsonEncode(
            context.map((key, value) => MapEntry(key, value.toString())));
      } catch (_) {
        return context.toString();
      }
    }
  }

  String? _emptyToNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> addToLog(LogModel log) async {
    final normalized = LogModel(
      id: log.id ?? _uuid.v4(),
      logType: normalizeLogType(log.logType),
      logMessage: LogFormatter.sanitize(log.logMessage ?? 'Unknown event'),
      logDateTime: log.logDateTime ?? DateTime.now(),
      logDetails: _emptyToNull(LogFormatter.sanitize(log.logDetails)),
      logStackTrace: _emptyToNull(LogFormatter.sanitize(log.logStackTrace)),
      logSource: _emptyToNull(LogFormatter.sanitize(log.logSource)),
      logContext: _emptyToNull(LogFormatter.sanitize(log.logContext)),
    );

    try {
      await openBox();
      await logHelper.addToLog(conversions.returnLogFromLogModel(normalized));
    } catch (_) {
      // Swallow logging failures so callers can always report errors safely.
    }
  }

  Future<void> logInfo(
    String message, {
    String? source,
    Map<String, dynamic>? context,
  }) {
    return addToLog(LogModel(
      logType: LogTypes.log,
      logMessage: LogFormatter.sanitize(message),
      logDateTime: DateTime.now(),
      logSource: source,
      logContext: _encodeContext(context),
    ));
  }

  Future<void> logWarning({
    required String summary,
    Object? error,
    StackTrace? stackTrace,
    String? details,
    String? source,
    Map<String, dynamic>? context,
  }) {
    return _logWithLevel(
      level: LogTypes.warning,
      summary: summary,
      error: error,
      stackTrace: stackTrace,
      details: details,
      source: source,
      context: context,
    );
  }

  Future<void> logError({
    required String summary,
    Object? error,
    StackTrace? stackTrace,
    String? details,
    String? source,
    Map<String, dynamic>? context,
  }) {
    return _logWithLevel(
      level: LogTypes.error,
      summary: summary,
      error: error,
      stackTrace: stackTrace,
      details: details,
      source: source,
      context: context,
    );
  }

  Future<void> _logWithLevel({
    required String level,
    required String summary,
    Object? error,
    StackTrace? stackTrace,
    String? details,
    String? source,
    Map<String, dynamic>? context,
  }) {
    final detailParts = <String>[];
    if (details != null && details.trim().isNotEmpty) {
      detailParts.add(details.trim());
    }
    if (error != null) {
      detailParts.add('${error.runtimeType}: $error');
    }

    return addToLog(LogModel(
      logType: level,
      logMessage: LogFormatter.sanitize(summary),
      logDateTime: DateTime.now(),
      logDetails: detailParts.isEmpty ? null : detailParts.join('\n'),
      logStackTrace: (stackTrace ?? StackTrace.current).toString(),
      logSource: source,
      logContext: _encodeContext(context),
    ));
  }

  Future<Map<String, String>> _exportMetadata() async {
    final metadata = <String, String>{
      'Platform': Platform.operatingSystem,
      'OS version': Platform.operatingSystemVersion,
    };
    try {
      final info = await PackageInfo.fromPlatform();
      metadata['App'] = '${info.appName} ${info.version}+${info.buildNumber}';
    } catch (_) {
      // Metadata is best-effort only.
    }
    return metadata;
  }

  /// Writes all current logs to a shareable text file and returns it.
  Future<File> exportLogsToFile({List<LogModel>? logs}) async {
    final entries = logs ?? await listFromLog();
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final exportDirectory =
        Directory(p.join(documentsDirectory.path, 'panaudio', 'exports'));
    final metadata = await _exportMetadata();
    return LogFormatter.writeExport(
      logs: entries,
      directory: exportDirectory,
      metadata: metadata,
    );
  }
}
