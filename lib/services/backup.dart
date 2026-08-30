import 'dart:convert';

import 'json.dart';
import 'prefs.dart';
import 'source/source_registry.dart';

/// Sao lưu / khôi phục dữ liệu xem bằng **một file JSON**.
///
/// Đây là đường đồng bộ không cần máy chủ: xuất ở máy này, bưng file qua bất kỳ
/// đâu (Zalo, Drive, USB), nhập ở máy kia. Nhập là **trộn** chứ không đè — mỗi
/// phim giữ bản xem xa nhất theo dấu thời gian — nên nhập qua nhập lại, hay
/// nhập chéo hai chiều, đều không mất tiến độ.
///
/// Cố ý **không nén**: cả kho chỉ vài trăm KB, để JSON thô thì mở bằng Notepad
/// là đọc/sửa/soi được — đúng cái mình cần khi file sao lưu có vấn đề.
///
/// Nội dung gói theo:
/// - `watching`  — danh sách "Đang xem" của mọi nguồn (kèm bìa, tên -> khỏi gọi mạng)
/// - `progress`  — chỗ xem dở từng tập, gom theo `MovieSource.id`
/// - `settings`  — nguồn đang chọn, bộ lọc, tốc độ phát
///
/// Cố ý **bỏ ra ngoài**: không có token đăng nhập (app chưa có tài khoản) và
/// cache feed (tải lại được).
class BackupService {
  BackupService(this._prefs);

  final Prefs _prefs;

  /// Dấu nhận dạng file — nhập nhầm file JSON của app khác thì báo ngay.
  static const appTag = 'mephim.backup';

  /// Số hiệu định dạng. Tăng khi hình dạng dữ liệu đổi kiểu không đọc ngược
  /// được; app từ chối file có số hiệu **lớn hơn** số nó biết.
  static const formatVersion = 1;

  /// Tên file gợi ý, có ngày để nhiều bản sao lưu không đè nhau.
  static String fileNameFor(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'mephim-backup-'
        '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}.json';
  }

  // ---------------- Xuất ----------------

  /// Gói toàn bộ dữ liệu xem + tuỳ chọn thành map JSON.
  Map<String, dynamic> export() {
    final progress = <String, dynamic>{};
    for (final source in SourceRegistry.all) {
      final table = _prefs.watchProgress.exportTable(source);
      if (table.isNotEmpty) progress[source.id] = table;
    }
    return {
      'app': appTag,
      'version': formatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'watching': _prefs.localWatching.exportRaw(),
      'progress': progress,
      'settings': _prefs.exportSettings(),
    };
  }

  /// Nội dung file sao lưu (JSON thụt lề 2 — người đọc được).
  String exportJson() => const JsonEncoder.withIndent('  ').convert(export());

  // ---------------- Nhập ----------------

  /// Giải mã + kiểm tra nội dung file. Ném [BackupFormatException] với lời giải
  /// thích bằng tiếng Việt nếu file không dùng được — nơi gọi hiện thẳng ra
  /// snackbar, khỏi phải tự đoán lỗi.
  static Map<String, dynamic> decode(String text) {
    final Object? parsed;
    try {
      parsed = jsonDecode(text);
    } on FormatException {
      throw const BackupFormatException('File không phải JSON hợp lệ.');
    }
    if (parsed is! Map) {
      throw const BackupFormatException('File sao lưu sai cấu trúc.');
    }
    final data = JsonMap.from(parsed);
    if (Json.text(data['app']) != appTag) {
      throw const BackupFormatException(
        'Đây không phải file sao lưu của app này.',
      );
    }
    final version = Json.integer(data['version']);
    if (version > formatVersion) {
      throw BackupFormatException(
        'File tạo bởi bản app mới hơn (định dạng v$version). '
        'Cập nhật app rồi nhập lại.',
      );
    }
    return data;
  }

  /// Trộn [data] vào dữ liệu của máy này.
  ///
  /// "Đang xem" và chỗ xem dở luôn được trộn (an toàn — chỉ tiến, không lùi).
  /// Tuỳ chọn thì phải xin phép qua [restoreSettings] vì nó **đè**: nguồn/độ
  /// phát hợp máy này chưa chắc hợp máy kia.
  Future<BackupReport> import(
    Map<String, dynamic> data, {
    bool restoreSettings = false,
  }) async {
    var watching = 0;
    final rawWatching = data['watching'];
    if (rawWatching is List) {
      watching = await _prefs.localWatching.mergeRaw(
        rawWatching.whereType<Map>().map(JsonMap.from).toList(),
      );
    }

    var episodes = 0;
    var skippedSources = 0;
    final rawProgress = data['progress'];
    if (rawProgress is Map) {
      for (final entry in rawProgress.entries) {
        final source = SourceRegistry.byId(entry.key.toString());
        if (source.id != entry.key.toString()) {
          skippedSources++; // nguồn đã bị gỡ khỏi app -> bỏ, đừng đoán bừa
          continue;
        }
        if (entry.value is! Map) continue;
        episodes += await _prefs.watchProgress.mergeTable(
          source,
          JsonMap.from(entry.value as Map),
        );
      }
    }

    var settingsRestored = false;
    var hiddenSources = 0;
    final rawSettings = data['settings'];
    if (restoreSettings && rawSettings is Map) {
      await _prefs.restoreSettings(JsonMap.from(rawSettings));
      settingsRestored = true;
    } else if (rawSettings is Map) {
      // Nguồn đã giấu đi theo file kể cả khi **không** lấy tuỳ chọn: nguồn chết
      // là chết ở mọi máy, còn bộ lọc hay độ phát thì mỗi máy một khác. Trộn
      // theo dấu thời gian từng nguồn nên bỏ giấu ở máy này không bị file cũ
      // của máy kia giấu lại.
      hiddenSources = await _prefs.mergeHiddenSources(
        JsonMap.from(rawSettings),
      );
    }

    return BackupReport(
      watching: watching,
      episodes: episodes,
      skippedSources: skippedSources,
      settingsRestored: settingsRestored,
      hiddenSources: hiddenSources,
    );
  }
}

/// Kết quả một lượt nhập — để báo cho người dùng đúng cái đã đổi.
class BackupReport {
  /// Số phim trong "Đang xem" **được đổi** bởi lượt nhập — thêm mới hoặc đẩy
  /// tiến độ/tập lên (xem mới hơn). Mục không đổi thì không đếm.
  final int watching;

  /// Số tập được cập nhật chỗ xem dở.
  final int episodes;

  /// Số nguồn trong file mà app này không còn hỗ trợ (đã bỏ qua).
  final int skippedSources;

  final bool settingsRestored;

  /// Số nguồn được giấu / hiện lại theo bản của máy kia.
  final int hiddenSources;

  const BackupReport({
    required this.watching,
    required this.episodes,
    required this.skippedSources,
    required this.settingsRestored,
    this.hiddenSources = 0,
  });

  bool get isEmpty =>
      watching == 0 && episodes == 0 && !settingsRestored && hiddenSources == 0;

  /// Câu tóm tắt hiện lên snackbar sau khi nhập.
  String get summary {
    if (isEmpty) {
      return 'Không có gì mới — máy này đã xem xa hơn hoặc bằng file.';
    }
    final parts = <String>[
      if (watching > 0) '$watching phim',
      if (episodes > 0) '$episodes tập',
      if (settingsRestored) 'cài đặt',
      if (hiddenSources > 0) '$hiddenSources nguồn đã ẩn',
    ];
    final tail = skippedSources > 0
        ? ' (bỏ qua $skippedSources nguồn app không còn hỗ trợ)'
        : '';
    return 'Đã nhập ${parts.join(', ')}.$tail';
  }
}

/// File sao lưu không dùng được — [message] đã là tiếng Việt cho người dùng.
class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);
  @override
  String toString() => message;
}
