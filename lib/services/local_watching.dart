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

  // ----- Xuất / nhập (sao lưu) -----

  /// Các mục thô (map JSON) để đóng gói vào file sao lưu.
  List<Map<String, dynamic>> exportRaw() => _raw();

  /// Trộn danh sách mục từ file sao lưu vào máy này. Đích là nguồn của
  /// `sourceLane` — mục lạ nguồn bị bỏ (không biết id thật nên không đoán).
  ///
  /// Với mỗi (nguồn, phim): nếu máy này chưa có thì thêm vào; nếu đã có thì giữ
  /// bản xem gần nhất (`updatedAt`) — chỉ tiến, không lùi. Trả số mục thêm mới.
  Future<int> mergeRaw(
    List<Map<String, dynamic>> imported, {
    String sourceLane = '',
  }) async {
    final own = _raw();
    var changed = 0;
    for (final raw in imported) {
      final source = Json.text(raw['source'], or: sourceLane);
      if (source.isEmpty) continue; // mục không rõ nguồn -> bỏ, đừng đoán bừa
      final movie = raw['movie'] is Map
          ? JsonMap.from(raw['movie'] as Map)
          : null;
      if (movie == null) continue;
      final movieId = movie['id']?.toString() ?? '';
      if (movieId.isEmpty) continue;

      final found = own.indexWhere(
        (m) => m['source'] == source && m['movie']?['id'] == movieId,
      );
      if (found < 0) {
        // Mục mới — trước hết theo thời điểm file (đưa lên đầu theo ngày xem).
        own.add({...raw, 'source': source});
        changed++;
      } else {
        // Mục đã có: chỉ ghi đè khi file xem *gần hơn* — hòn đá là `changed` để
        // báo cáo nhập không lầm tưởng "không có gì mới" khi chỉ đẩy tiến độ.
        final ownT = Json.date(own[found]['updatedAt']);
        final inT = Json.date(raw['updatedAt']);
        if (inT != null &&
            inT.isAfter(ownT ?? DateTime.fromMillisecondsSinceEpoch(0))) {
          own[found] = {...raw, 'source': source};
          changed++;
        }
      }
    }
    // Sắp mới nhất trước rồi cắt hạn mức — y như `record`.
    own.sort(
      (a, b) =>
          (Json.date(b['updatedAt']) ?? DateTime.fromMillisecondsSinceEpoch(0))
              .compareTo(
                Json.date(a['updatedAt']) ??
                    DateTime.fromMillisecondsSinceEpoch(0),
              ),
    );
    if (own.length > _maxEntries) {
      own.removeRange(_maxEntries, own.length);
    }
    await _sp.setString(_kKey, jsonEncode(own));
    return changed;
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
