import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

/// Mức nghiêm trọng của một dòng nhật ký — quyết định màu khi render ở tab "Log".
enum AppLogLevel { info, success, warn, error }

/// Một dòng nhật ký: thời điểm + mức + tag + nội dung.
class AppLogEntry {
  final DateTime time;
  final AppLogLevel level;
  final String tag;
  final String message;

  const AppLogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
  });

  /// `HH:MM:SS` — đủ để đọc trình tự, không cần ngày trong một phiên.
  String get timeLabel {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}

/// Nhật ký chạy trong bộ nhớ cho toàn app — hiển thị ở tab "Log".
///
/// Là **singleton** (giống `EpubDownloadService.instance` bên me-truyen-chu) để
/// mọi lớp — `SourceHttp`, `MovieApi`, store tiến độ, player — ghi vào cùng một
/// nơi mà không cần truyền dependency qua từng tầng. Tròn vòng đời trong phiên,
/// có hạn mức [maxEntries] để không phình RAM.
///
/// UI render theo [revision] (đếm tăng mỗi lần ghi) nên nhận ngay dòng mới.
class AppLog {
  AppLog._();
  static final AppLog instance = AppLog._();

  static const int maxEntries = 500;

  final List<AppLogEntry> _entries = [];
  final ValueNotifier<int> _revision = ValueNotifier(0);

  ValueListenable<int> get revision => _revision;
  List<AppLogEntry> get entries => List.unmodifiable(_entries);
  bool get isEmpty => _entries.isEmpty;

  void write(AppLogLevel level, String tag, String message) {
    _entries.add(
      AppLogEntry(
        time: DateTime.now(),
        level: level,
        tag: tag,
        message: message,
      ),
    );
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    _revision.value++;
  }

  void info(String tag, String message) =>
      write(AppLogLevel.info, tag, message);
  void success(String tag, String message) =>
      write(AppLogLevel.success, tag, message);
  void warn(String tag, String message) =>
      write(AppLogLevel.warn, tag, message);
  void error(String tag, String message) =>
      write(AppLogLevel.error, tag, message);

  void clear() {
    _entries.clear();
    _revision.value++;
  }
}
