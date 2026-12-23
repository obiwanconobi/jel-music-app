class LogModel {
  String? id;

  /// User-facing severity: "Error", "Warning" or "Log".
  String? logType;

  /// Brief, user-friendly summary shown in the log viewer.
  String? logMessage;

  DateTime? logDateTime;

  /// Full technical details captured for error reports.
  String? logDetails;

  /// Stack trace captured when the error occurred.
  String? logStackTrace;

  /// Where the event/error originated, e.g. "MusicController.playSong".
  String? logSource;

  /// Extra structured context encoded as JSON.
  String? logContext;

  LogModel({
    this.id,
    this.logType,
    this.logMessage,
    this.logDateTime,
    this.logDetails,
    this.logStackTrace,
    this.logSource,
    this.logContext,
  });
}
