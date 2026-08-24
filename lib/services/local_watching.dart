import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/watch.dart';
import 'app_log.dart';
import 'json.dart';

/// Danh sách "Đang xem" **cục bộ, dùng chung cho mọi nguồn**.
///
/// Mỗi mục gắn `MovieSource.id` của nguồn mà phim thuộc về — cùng `movieId` ở hai
/// nguồn khác nhau là hai bản ghi khác nhau. Nhờ vậy tab "Đang xem" hiển thị
/// chung mọi nguồn, không phụ thuộc nguồn đang chọn.
///
/// Mỗi mục là bản **tĩnh** (tên, ảnh, tập) để render thẻ; vị trí phát mịn nằm ở
/// `WatchProgressStore`. Bảng bị cắt theo LRU để SharedPreferences không phình.
class LocalWatchingStore {
  LocalWatchingStore(this._sp);

  final SharedPreferences _sp;

  static const _kKey = 'local_watching';
  static const _maxEntries = 200;

  /// Toàn bộ mục xem của **mọi nguồn**, mới nhất trước.
  List<Watch> all() => _raw().map(Watch.fromStore).toList();

  /// Ghi nhận đang xem một tập: đưa phim lên đầu, cập nhật tập + ảnh + thời điểm,
  /// cắt bớt mục cũ nếu vượt hạn mức. Giữ [position]/[duration] ở đây để render
  /// thanh tiến độ ngay không cần mở store kia.
  Future<void> record(String sourceId, {required Watch watch}) async {
    if (watch.movie.id.isEmpty) return;
    final items = _raw()
      ..removeWhere(
        (m) => m['source'] == sourceId && m['movie']?['id'] == watch.movie.id,
      );
    items.insert(0, watch.toStore());
    if (items.length > _maxEntries) {
      items.removeRange(_maxEntries, items.length);
    }
    AppLog.instance.info(
      'Đang xem',
      '${watch.movie.title} · ${watch.episodeLabel}',
    );
    await _sp.setString(_kKey, jsonEncode(items));
  }

  /// Xoá một mục — dùng khi người dùng swipe bỏ khỏi "Đang xem".
  Future<void> remove(String sourceId, String movieId) async {
    AppLog.instance.warn('Đang xem', 'Xoá khỏi danh sách: $movieId');
    final items = _raw()
      ..removeWhere(
        (m) => m['source'] == sourceId && m['movie']?['id'] == movieId,
      );
    await _sp.setString(_kKey, jsonEncode(items));
  }

  List<Map<String, dynamic>> _raw() {
    final raw = _sp.getString(_kKey) ?? '';
    if (raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List
          ? decoded.whereType<Map>().map(JsonMap.from).toList()
          : [];
    } on FormatException {
      return []; // dữ liệu hỏng -> bỏ, ghi lại từ đầu
    }
  }
}
