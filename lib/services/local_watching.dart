import 'dart:convert';

import 'package:flutter/foundation.dart';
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
///
/// Báo cho người nghe (thanh điều hướng, tab Đang xem) mỗi lần kho đổi — kho bị
/// ghi từ nhiều phía: xem phim, trộn sao lưu, lượt soát tập mới.
class LocalWatchingStore extends ChangeNotifier {
  LocalWatchingStore(this._sp);

  final SharedPreferences _sp;

  static const _kKey = 'local_watching';
  static const _maxEntries = 200;

  /// Đếm sẵn số phim đang có tập mới: `build` của thanh điều hướng chạy mỗi
  /// khung hình, không thể giải mã 200 mục JSON mỗi lần.
  int? _freshCount;

  /// Số phim có tập mới chưa xem — con số trên chấm đỏ tab "Đang xem".
  int get freshCount =>
      _freshCount ??= all().where((w) => w.freshEpisodes > 0).length;

  /// Toàn bộ mục xem của **mọi nguồn**, mới nhất trước.
  List<Watch> all() => _raw().map(Watch.fromStore).toList();

  /// Ghi nhận đang xem một tập: đưa phim lên đầu, cập nhật tập + ảnh + thời điểm,
  /// cắt bớt mục cũ nếu vượt hạn mức. Giữ [position]/[duration] ở đây để render
  /// thanh tiến độ ngay không cần mở store kia.
  Future<void> record(String sourceId, {required Watch watch}) async {
    if (watch.movie.id.isEmpty) return;
    final items = _raw();
    final slot = items.indexWhere(
      (m) => m['source'] == sourceId && m['movie']?['id'] == watch.movie.id,
    );
    // Đang xem là đang nhìn thấy danh sách tập -> mốc "đã thấy" nhảy lên bằng
    // số tập hiện có, huy hiệu tập mới tắt. Nguồn không cho số tập (0) thì
    // **giữ mốc cũ**, đừng xoá: mất mốc là lượt soát sau phải dựng lại từ đầu
    // và im lặng mất một vòng, tập ra trong lúc đó không ai báo.
    final seen = watch.movie.episodeCurrent > 0
        ? watch.movie.episodeCurrent
        : (slot < 0 ? 0 : Json.integer(items[slot]['seenEpisodes']));
    final checked = slot < 0 ? null : items[slot]['checkedAt'];
    if (slot >= 0) items.removeAt(slot);
    items.insert(0, {
      ...watch.toStore(),
      'seenEpisodes': seen,
      'checkedAt': checked,
    });
    if (items.length > _maxEntries) {
      items.removeRange(_maxEntries, items.length);
    }
    AppLog.instance.info(
      'Đang xem',
      '${watch.movie.title} · ${watch.episodeLabel}',
    );
    await _save(items);
  }

  /// Các mục đáng đi hỏi nguồn xem đã ra tập mới chưa — mới xem trước, bỏ mục
  /// vừa hỏi cách đây chưa quá [ttl].
  ///
  /// Kho dài tới 200 mục trải trên nhiều nguồn: hỏi hết mỗi lần mở tab là tự
  /// đánh sập mình. [limit] + [ttl] giữ mỗi lượt soát ở mức vài chục request
  /// cách nhau nửa tiếng.
  List<Watch> dueForCheck({
    required Duration ttl,
    int limit = 20,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final out = <Watch>[];
    for (final m in _raw()) {
      if (out.length >= limit) break;
      final w = Watch.fromStore(m);
      if (w.movie.id.isEmpty || w.source.isEmpty) continue;
      // Phim lẻ không bao giờ ra thêm tập — hỏi lại là phí một request.
      if (!w.movie.hasSeries) continue;
      final checked = w.checkedAt;
      if (checked != null && at.difference(checked) < ttl) continue;
      out.add(w);
    }
    return out;
  }

  /// Ghi kết quả một lượt hỏi nguồn: đóng dấu giờ hỏi + cập nhật số tập đã ra.
  /// Trả `true` khi phim **vừa có thêm tập** so với mốc đã thấy.
  ///
  /// [latest] `<= 0` là hỏi hụt (nguồn lỗi, phim bị gỡ): vẫn đóng dấu giờ để
  /// lượt sau lùi lại, nhưng không đụng số liệu — nguồn chết mà cứ hỏi lại mỗi
  /// lần mở tab thì lượt soát nào cũng phải chờ nó.
  Future<bool> noteLatest(
    String sourceId,
    String movieId,
    int latest, {
    DateTime? now,
  }) async {
    final items = _raw();
    final slot = items.indexWhere(
      (m) => m['source'] == sourceId && m['movie']?['id'] == movieId,
    );
    if (slot < 0) return false;
    final m = items[slot];
    m['checkedAt'] = (now ?? DateTime.now()).toIso8601String();
    var fresh = false;
    if (latest > 0) {
      final movie = m['movie'] is Map
          ? JsonMap.from(m['movie'] as Map)
          : <String, dynamic>{};
      movie['episodeCurrent'] = latest;
      m['movie'] = movie;
      final seen = Json.integer(m['seenEpisodes']);
      if (seen <= 0) {
        // Lần đầu biết số tập thì lấy làm mốc rồi im: không mốc mà báo thì hoá
        // ra báo cả những tập vốn nằm đó từ trước.
        m['seenEpisodes'] = latest;
      } else {
        fresh = latest > seen;
      }
    }
    await _save(items);
    return fresh;
  }

  /// Đánh dấu đã xem hết chỗ mới của một phim — mốc "đã thấy" nhảy lên bằng số
  /// tập đang biết.
  ///
  /// Gọi khi người dùng **mở phim ra**, không đợi xem xong tập: đã nhìn thấy
  /// danh sách tập rồi mà huy hiệu vẫn đỏ thì lần sau không ai tin nó.
  Future<void> markSeen(String sourceId, String movieId) async {
    final items = _raw();
    final slot = items.indexWhere(
      (m) => m['source'] == sourceId && m['movie']?['id'] == movieId,
    );
    if (slot < 0) return;
    final m = items[slot];
    final latest = m['movie'] is Map
        ? Json.integer(JsonMap.from(m['movie'] as Map)['episodeCurrent'])
        : 0;
    if (latest <= 0 || Json.integer(m['seenEpisodes']) >= latest) return;
    m['seenEpisodes'] = latest;
    await _save(items);
  }

  /// Xoá một mục — dùng khi người dùng swipe bỏ khỏi "Đang xem".
  Future<void> remove(String sourceId, String movieId) async {
    AppLog.instance.warn('Đang xem', 'Xoá khỏi danh sách: $movieId');
    final items = _raw()
      ..removeWhere(
        (m) => m['source'] == sourceId && m['movie']?['id'] == movieId,
      );
    await _save(items);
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
    await _save(own);
    return changed;
  }

  /// Chỗ ghi duy nhất của kho: lưu, bỏ số đếm đã tính sẵn, rồi báo người nghe.
  Future<void> _save(List<Map<String, dynamic>> items) async {
    await _sp.setString(_kKey, jsonEncode(items));
    _freshCount = null;
    notifyListeners();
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
