import 'dart:io';

import 'package:jel_music/models/log.dart';

class LogFormatter {
  static final RegExp _querySecretPattern = RegExp(
    r'''([?&](?:api_key|p|password|token|access_token)=)[^&\s"'<>]+''',
    caseSensitive: false,
  );

  static final RegExp _jsonSecretPattern = RegExp(
    r'''("(?:accessToken|access_token|password|pw|token|api_key)"\s*:\s*")[^"]*(")''',
    caseSensitive: false,
  );

  static final RegExp _headerSecretPattern = RegExp(
    r'''((?:X-MediaBrowser-Token|X-Emby-Token|Authorization)\s*:\s*)(?:Bearer\s+)?[^\s,;"']+''',
    caseSensitive: false,
  );

  static final RegExp _plainSecretPattern = RegExp(
    r'''((?:accessToken|access_token|token|password)=)[^&\s"'<>]+''',
    caseSensitive: false,
  );

  /// Removes credentials/tokens from log text before it is stored or exported.
  static String sanitize(String? input) {
    if (input == null || input.isEmpty) return '';
    var result = input;
    result = result.replaceAllMapped(
      _querySecretPattern,
      (match) => '${match[1]}***',
    );
    result = result.replaceAllMapped(
      _jsonSecretPattern,
      (match) => '${match[1]}***${match[2]}',
    );
    result = result.replaceAllMapped(
      _headerSecretPattern,
      (match) => '${match[1]}***',
    );
    result = result.replaceAllMapped(
      _plainSecretPattern,
      (match) => '${match[1]}***',
    );
    return result;
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String formatTimestamp(DateTime dateTime) {
    return '${dateTime.year.toString().padLeft(4, '0')}-'
        '${_two(dateTime.month)}-${_two(dateTime.day)} '
        '${_two(dateTime.hour)}:${_two(dateTime.minute)}:${_two(dateTime.second)}';
  }

  static String _fileTimestamp(DateTime dateTime) {
    return '${dateTime.year.toString().padLeft(4, '0')}'
        '${_two(dateTime.month)}${_two(dateTime.day)}-'
        '${_two(dateTime.hour)}${_two(dateTime.minute)}${_two(dateTime.second)}';
  }

  static String formatExport(
    List<LogModel> logs, {
    DateTime? exportedAt,
    Map<String, String>? metadata,
  }) {
    final buffer = StringBuffer();
    final when = exportedAt ?? DateTime.now();

    buffer.writeln('PanAudio Log Export');
    buffer.writeln('Exported: ${formatTimestamp(when)}');
    if (metadata != null) {
      metadata.forEach((key, value) {
        if (value.trim().isNotEmpty) {
          buffer.writeln('$key: ${sanitize(value)}');
        }
      });
    }
    buffer.writeln('Entries: ${logs.length}');
    buffer.writeln();
    buffer.writeln('=' * 80);

    for (final log in logs) {
      final type = sanitize(log.logType ?? 'Log').toUpperCase();
      final timestamp = formatTimestamp(log.logDateTime ?? when);
      final source = sanitize(log.logSource ?? '').trim();
      final heading = source.isEmpty
          ? '[$timestamp] $type'
          : '[$timestamp] $type | $source';
      buffer.writeln(heading);
      buffer.writeln('Summary: ${sanitize(log.logMessage ?? '(no summary)')}');

      final details = sanitize(log.logDetails ?? '').trim();
      if (details.isNotEmpty) {
        buffer.writeln('Details: $details');
      }

      final context = sanitize(log.logContext ?? '').trim();
      if (context.isNotEmpty) {
        buffer.writeln('Context: $context');
      }

      final stackTrace = sanitize(log.logStackTrace ?? '').trim();
      if (stackTrace.isNotEmpty) {
        buffer.writeln('Stack trace:');
        buffer.writeln(stackTrace);
      }

      buffer.writeln('-' * 80);
    }

    return buffer.toString();
  }

  static Future<File> writeExport({
    required List<LogModel> logs,
    required Directory directory,
    DateTime? exportedAt,
    Map<String, String>? metadata,
  }) async {
    final when = exportedAt ?? DateTime.now();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final file = File(
      '${directory.path}${Platform.pathSeparator}'
      'panaudio-logs-${_fileTimestamp(when)}.txt',
    );
    final contents = formatExport(
      logs,
      exportedAt: when,
      metadata: metadata,
    );
    await file.writeAsString(contents, flush: true);
    return file;
  }
}
