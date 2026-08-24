import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'json.dart';
import 'source/movie_source.dart';

/// Vị trí phát dở chính xác của từng ([movieId], [season], [episodeIndex]).
///
/// Tách theo `MovieSource.id` vì id phim của mỗi nguồn là không gian riêng —
/// trùng số là chuyện thường. Bảng bị cắt bớt theo kiểu LRU để SharedPreferences
/// không phình mãi.
///
/// Hình dạng dữ liệu:
/// `{"<movieId>": {"<season>:<ep>": {"p": ms, "d": ms, "t": epoch}}}`.
///
/// Đây là vị trí **mịn** (cập nhật mỗi vài giây khi phát) — danh sách "Đang xem"
/// (`LocalWatchingStore`) lưu bản tĩnh để render thẻ; mở lại thì đọc đây để seek.
class WatchProgressStore {
  WatchProgressStore(this._sp);

  final SharedPreferences _sp;

  static const _kPrefix = 'watch_progress';
  static const _kPos = 'p';
  static const _kDur = 'd';
  static const _kSeenAt = 't';

  /// Số (movie, season, ep) giữ lại — đủ cho vài chục phim đang xem dở.
  static const _maxEntries = 300;

  /// Vị trí đã lưu, `null` nếu chưa từng xem.
  ({int positionMs, int durationMs})? spot(
    MovieSource source, {
    required String movieId,
    required int season,
    required int episodeIndex,
  }) {
    final entry = _episode(_table(source)[movieId], season, episodeIndex);
    if (entry is! Map) return null;
    return (
      positionMs: Json.integer(entry[_kPos]),
      durationMs: Json.integer(entry[_kDur]),
    );
  }

  Future<void> save(
    MovieSource source, {
    required String movieId,
    required int season,
    required int episodeIndex,
    required int positionMs,
    required int durationMs,
  }) async {
    final table = _table(source);
    final movie = <String, dynamic>{...?_movie(table[movieId])};
    movie['$season:$episodeIndex'] = <String, dynamic>{
      _kPos: math.max(positionMs, 0),
      _kDur: math.max(durationMs, 0),
      _kSeenAt: DateTime.now().millisecondsSinceEpoch,
    };
    table[movieId] = movie;
    await _sp.setString(_key(source), jsonEncode(_pruned(table)));
  }

  String _key(MovieSource source) => '${_kPrefix}_${source.id}';

  JsonMap _table(MovieSource source) {
    final raw = _sp.getString(_key(source)) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? JsonMap.from(decoded) : {};
    } on FormatException {
      return {}; // dữ liệu hỏng -> bỏ, ghi lại từ đầu
    }
  }

  static JsonMap? _movie(dynamic v) => v is Map ? JsonMap.from(v) : null;

  static dynamic _episode(dynamic movie, int season, int episodeIndex) {
    final m = _movie(movie);
    return m?['$season:$episodeIndex'];
  }

  /// Giữ [_maxEntries] tập được đụng tới gần nhất, bỏ phần còn lại.
  JsonMap _pruned(JsonMap table) {
    final all =
        <({String movieId, int season, int ep, int seenAt, dynamic entry})>[
          for (final movie in table.entries)
            for (final entry in (_movie(movie.value) ?? const {}).entries)
              (
                movieId: movie.key,
                season: _seasonOf(entry.key),
                ep: _epOf(entry.key),
                seenAt: entry.value is Map
                    ? Json.integer((entry.value as Map)[_kSeenAt])
                    : 0,
                entry: entry.value,
              ),
        ];
    if (all.length <= _maxEntries) return table;

    all.sort((a, b) => b.seenAt.compareTo(a.seenAt));
    final kept = <String, JsonMap>{};
    for (final e in all.take(_maxEntries)) {
      (kept[e.movieId] ??= {})['${e.season}:${e.ep}'] = e.entry;
    }
    return kept;
  }

  static int _seasonOf(String key) => int.tryParse(key.split(':').first) ?? 0;
  static int _epOf(String key) =>
      int.tryParse(key.split(':').length > 1 ? key.split(':')[1] : '') ?? 0;
}
