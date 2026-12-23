import 'package:hive/hive.dart';
import 'package:jel_music/hive/classes/log.dart';

class LogHelper {
  late Box<Log> logBox;

  Future<void> openBox() async {
    if (!Hive.isBoxOpen('logs')) {
      await Hive.openBox<Log>('logs');
    }
    logBox = Hive.box<Log>('logs');
  }

  Future<void> addToLog(Log log) async {
    await logBox.add(log);
  }

  List<Log> listFromLog() {
    var list = logBox.values.toList();
    list.sort((a, b) => -a.logDateTime.compareTo(b.logDateTime));
    return list;
  }

  Future<void> clearLog() async {
    await logBox.clear();
  }
}
