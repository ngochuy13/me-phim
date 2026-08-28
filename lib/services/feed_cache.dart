import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/movie.dart';
import 'api_types.dart';

/// Cache trang-1 của feed "Phim mới" để khởi động nhanh: mở app render ngay
/// vài phim lần trước rồi mới tải nền bản mới (stale-while-revalidate).
///
/// Lưu **theo (nguồn, bộ lọc)** — mỗi tổ hợp là một slot riêng, nên đổi lọc/
/// nguồn không trả nhầm phim. Dữ liệu là view-model thuần
/// ([Movie.toCache]/[Movie.fromCache]) nên ghi/đọc JSON trong bộ nhớ SharedPrefs
/// là đủ; không cần file/isolate như bên đọc truyện (chỉ một trang, ít phim).
class FeedCache {
  FeedCache(this._sp);

  final SharedPreferences _sp;

  static const _kPrefix = 'feed_cache';
  static const _kMovies = 'movies';

  /// Viết trang-1 (phim) của (nguồn, lọc) vào slot.
  Future<void> save({
    required String sourceId,
    required MovieFilter filter,
    required List<Movie> movies,
  }) async {
    if (movies.isEmpty) return;
    final slot = <String, dynamic>{
      _kMovies: [for (final m in movies) m.toCache()],
    };
    await _sp.setString(_key(sourceId, filter), jsonEncode(slot));
  }

  /// Đọc phim đã cache (mọi lứa tuổi) — gọi khi chưa có gì để hiện ngay.
  List<Movie>? read({
    required String sourceId,
    required MovieFilter filter,
  }) {
    final raw = _sp.getString(_key(sourceId, filter));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final movies = decoded[_kMovies];
      if (movies is! List) return null;
      return [
        for (final m in movies)
          if (m is Map)
            Movie.fromCache(Map<String, dynamic>.from(m)),
      ];
    } on FormatException {
      return null; // dữ liệu hỏng -> coi như chưa có cache
    }
  }

  /// Xoá toàn bộ cache feed (dọn dữ liệu trong Cài đặt).
  Future<void> clear() async {
    final keys = _sp.getKeys().where((k) => k.startsWith(_kPrefix));
    for (final k in keys) {
      await _sp.remove(k);
    }
  }

  String _key(String sourceId, MovieFilter filter) {
    // Slot riêng cho từng tổ hợp lọc đang áp -> đổi lọc không trả nhầm phim.
    final parts = [
      sourceId,
      filter.sort.name,
      filter.type,
      filter.category.id,
      filter.country.id,
      filter.year,
    ];
    return '$_kPrefix:${parts.join('|')}';
  }
}
