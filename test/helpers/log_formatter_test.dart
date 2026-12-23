import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jel_music/helpers/log_formatter.dart';
import 'package:jel_music/models/log.dart';

void main() {
  group('LogFormatter.sanitize', () {
    test('redacts Jellyfin api_key query parameter', () {
      final result = LogFormatter.sanitize(
        'GET https://music.example/Items/1/Download?api_key=SECRET123&foo=bar',
      );

      expect(result, isNot(contains('SECRET123')));
      expect(result, contains('api_key=***'));
      expect(result, contains('foo=bar'));
    });

    test('redacts Subsonic password query parameter', () {
      final result = LogFormatter.sanitize(
        'https://music.example/rest/stream?id=1&u=conner&p=hunter2&v=1.16.1',
      );

      expect(result, isNot(contains('hunter2')));
      expect(result, contains('p=***'));
      expect(result, contains('u=conner'));
    });

    test('redacts JSON/text credential fields', () {
      final result = LogFormatter.sanitize(
        '{"accessToken":"token-value","password":"pass-value","Pw":"pw-value"}',
      );

      expect(result, isNot(contains('token-value')));
      expect(result, isNot(contains('pass-value')));
      expect(result, isNot(contains('pw-value')));
    });

    test('redacts authorization headers', () {
      final result = LogFormatter.sanitize(
        'X-MediaBrowser-Token: abc123\nAuthorization: Bearer zyx987',
      );

      expect(result, isNot(contains('abc123')));
      expect(result, isNot(contains('zyx987')));
    });
  });

  group('LogFormatter.formatExport', () {
    test('includes metadata and full entry details', () {
      final logs = [
        LogModel(
          id: '1',
          logType: 'Error',
          logMessage: "Couldn't play \"Song\"",
          logDateTime: DateTime(2026, 12, 23, 12, 0, 0),
          logSource: 'MusicController.playSong',
          logDetails: 'PlayerException: boom',
          logStackTrace: '#0 MusicController.playSong',
          logContext: '{"songId":"abc","serverType":"Jellyfin"}',
        ),
      ];

      final output = LogFormatter.formatExport(
        logs,
        exportedAt: DateTime(2026, 12, 23, 12, 34, 56),
        metadata: {'App': 'PanAudio 1.4.25'},
      );

      expect(output, contains('PanAudio Log Export'));
      expect(output, contains('Exported: 2026-12-23 12:34:56'));
      expect(output, contains('App: PanAudio 1.4.25'));
      expect(output,
          contains('[2026-12-23 12:00:00] ERROR | MusicController.playSong'));
      expect(output, contains("Summary: Couldn't play \"Song\""));
      expect(output, contains('Details: PlayerException: boom'));
      expect(output,
          contains('Context: {"songId":"abc","serverType":"Jellyfin"}'));
      expect(output, contains('Stack trace:'));
      expect(output, contains('#0 MusicController.playSong'));
    });

    test('keeps legacy entries readable without details', () {
      final logs = [
        LogModel(
          id: '1',
          logType: 'Log',
          logMessage: 'Sync Complete',
          logDateTime: DateTime(2026, 12, 23, 9, 5, 3),
        ),
      ];

      final output = LogFormatter.formatExport(
        logs,
        exportedAt: DateTime(2026, 12, 23, 12, 0, 0),
      );

      expect(output, contains('[2026-12-23 09:05:03] LOG'));
      expect(output, contains('Summary: Sync Complete'));
      expect(output, isNot(contains('Details:')));
    });

    test('writes export file to the given directory', () async {
      final directory = await Directory.systemTemp.createTemp('panaudio_logs_');
      addTearDown(() => directory.delete(recursive: true));
      final logs = [
        LogModel(
          id: '1',
          logType: 'Error',
          logMessage: 'Something failed',
          logDateTime: DateTime(2026, 12, 23, 12, 0, 0),
        ),
      ];

      final file = await LogFormatter.writeExport(
        logs: logs,
        directory: directory,
        exportedAt: DateTime(2026, 12, 23, 12, 34, 56),
      );

      expect(file.existsSync(), isTrue);
      expect(file.path, endsWith('panaudio-logs-20261223-123456.txt'));
      expect(await file.readAsString(), contains('Summary: Something failed'));
    });
  });
}
