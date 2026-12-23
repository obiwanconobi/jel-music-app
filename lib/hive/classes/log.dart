import 'package:hive/hive.dart';

part 'log.g.dart';

@HiveType(typeId: 4)
class Log extends HiveObject {
  Log({
    required this.id,
    required this.logType,
    required this.logMessage,
    required this.logDateTime,
    this.logDetails,
    this.logStackTrace,
    this.logSource,
    this.logContext,
  });

  @HiveField(0)
  String id;

  @HiveField(1)
  String logType;

  @HiveField(2)
  String logMessage;

  @HiveField(3)
  DateTime logDateTime;

  @HiveField(4)
  String? logDetails;

  @HiveField(5)
  String? logStackTrace;

  @HiveField(6)
  String? logSource;

  @HiveField(7)
  String? logContext;
}
