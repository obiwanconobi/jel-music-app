import 'dart:async';

import 'package:hive/hive.dart';
import 'package:jel_music/handlers/logger_handler.dart';

const String statsLoadErrorMessage =
    "Couldn't load statistics. Check your connection and try again.";
const String mostPlayedLoadErrorMessage =
    "Couldn't load most played songs. Check your connection and try again.";

Future<void> _logQueue = Future<void>.value();

Future<void> logStatsLoadFailure({
  required String summary,
  required Object error,
  required StackTrace stackTrace,
  required String source,
}) {
  if (!Hive.isBoxOpen('logs')) return Future<void>.value();
  final next = _logQueue.then(
    (_) => _writeLog(
      summary: summary,
      error: error,
      stackTrace: stackTrace,
      source: source,
    ),
  );
  _logQueue = next.catchError((_) {});
  return next;
}

Future<void> _writeLog({
  required String summary,
  required Object error,
  required StackTrace stackTrace,
  required String source,
}) async {
  await runZonedGuarded<Future<void>>(
    () async {
      try {
        await LogHandler().logError(
          summary: summary,
          error: error,
          stackTrace: stackTrace,
          source: source,
        );
      } catch (_) {
        // Logging must never replace the user-facing error state.
      }
    },
    (_, __) {
      // Swallow logging storage failures (e.g. Hive unavailable in tests).
    },
  );
}
