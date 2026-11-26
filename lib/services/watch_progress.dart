import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/episode.dart';
import 'json.dart';
import 'source/movie_source.dart';

/// Vị trí phát dở chính xác của từng ([movieId], [season], [episodeIndex]).
///
/// Tách theo `MovieSource.id` vì id phim của mỗi nguồn là không gian riêng —
/// trùng số là chuyện thường. Bảng bị cắt bớt theo kiểu LRU để SharedPreferences
/// không phình mãi.
///
/// Hình dạng dữ liệu:
/// `{"<movieId>": {"<season>:<ep>" | "id:<id tập>": {"p": ms, "d": ms, "t": epoch}}}`
/// — khoá `id:` cho nguồn khoá tập theo id (`SourceCapabilities.episodeKeyById`).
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

  /// Khoá của một tập trong bảng: id tập nếu có, không thì "mùa:số thứ tự".
  static String keyOf({
    required int season,
    required int episodeIndex,
    String episodeId = '',
  }) => episodeId.isEmpty ? '$season:$episodeIndex' : 'id:$episodeId';

  /// Khoá của [e] theo cách [source] khoá tập — để tra [movieProgress].
  static String keyIn(MovieSource source, Episode e) => keyOf(
    season: e.season,
    episodeIndex: e.index,
    episodeId: source.capabilities.episodeIdOf(e),
  );

  /// Vị trí đã lưu, `null` nếu chưa từng xem.
  ({int positionMs, int durationMs})? spot(
    MovieSource source, {
    required String movieId,
    required int season,
    required int episodeIndex,
    String episodeId = '',
  }) {
    final key = keyOf(
      season: season,
      episodeIndex: episodeIndex,
      episodeId: episodeId,
    );
    final entry = _movie(_table(source)[movieId])?[key];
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
    String episodeId = '',
  }) async {
    final table = _table(source);
    final movie = <String, dynamic>{...?_movie(table[movieId])};
    final key = keyOf(
      season: season,
      episodeIndex: episodeIndex,
      episodeId: episodeId,
    );
    movie[key] = <String, dynamic>{
      _kPos: math.max(positionMs, 0),
      _kDur: math.max(durationMs, 0),
      _kSeenAt: DateTime.now().millisecondsSinceEpoch,
    };
    table[movieId] = movie;
    await _sp.setString(_key(source), jsonEncode(_pruned(table)));
  }

  /// Tiến độ **mọi tập** của một phim: khoá [keyOf] -> tỉ lệ đã xem (0..1).
  ///
  /// Danh sách tập gọi hàm này **một lần** rồi tra bảng. Gọi [spot] cho từng
  /// dòng thì mỗi dòng lại `jsonDecode` cả bảng tiến độ của nguồn — với bộ 400
  /// tập là 400 lần parse cùng một chuỗi trong lúc đang cuộn.
  Map<String, double> movieProgress(MovieSource source, String movieId) {
    final movie = _movie(_table(source)[movieId]);
    if (movie == null) return const {};
    final out = <String, double>{};
    for (final e in movie.entries) {
      if (e.value is! Map) continue;
      final entry = e.value as Map;
      final dur = Json.integer(entry[_kDur]);
      final pos = Json.integer(entry[_kPos]);
      // Chưa biết độ dài (mới mở đã thoát) vẫn tính là đã đụng tới: cho một giá
      // trị dương nhỏ để dòng đó vẫn được đánh dấu "đang xem".
      out[e.key] = dur > 0 ? (pos / dur).clamp(0.0, 1.0) : (pos > 0 ? 0.01 : 0);
    }
    return out;
  }

  /// [movieProgress] gói thành hàm tra theo tập, khoá đúng kiểu của [source].
  double Function(Episode) progressOf(MovieSource source, String movieId) {
    final table = movieProgress(source, movieId);
    return (e) => table[keyIn(source, e)] ?? 0;
  }

  // ----- Xuất / nhập (sao lưu) -----

  /// Toàn bộ bảng tiến độ của [source] — dùng để đóng gói vào file sao lưu.
  /// Trả `{}` nếu nguồn chưa từng lưu gì.
  Map<String, dynamic> exportTable(MovieSource source) {
    final raw = _sp.getString(_key(source)) ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? JsonMap.from(decoded) : {};
    } on FormatException {
      return {}; // dữ liệu hỏng -> xuất rỗng, khỏi gói rác
    }
  }

  /// Trộn bảng tiến độ của nguồn từ file sao lưu vào máy này. Với mỗi
  /// (movieId, mùa:tập) giữ bản có dấu thời gian *xem gần nhất* — chỉ tiến
  /// không lùi, nhập qua nhập lại không mất chỗ đang xem. Trả số tập đã cập nhật.
  Future<int> mergeTable(MovieSource source, JsonMap table) async {
    final dst = _table(source);
    var updated = 0;
    for (final movie in table.entries) {
      final srcMovie = _movie(movie.value);
      if (srcMovie == null) continue;
      final dstMovie = dst[movie.key] is Map
          ? JsonMap.from(dst[movie.key] as Map)
          : <String, dynamic>{};
      for (final ep in srcMovie.entries) {
        final srcEntry = ep.value is Map ? JsonMap.from(ep.value as Map) : null;
        if (srcEntry == null) continue;
        final srcSeen = Json.integer(srcEntry[_kSeenAt]);
        final dstSeen = Json.integer(
          dstMovie[ep.key] is Map ? (dstMovie[ep.key] as Map)[_kSeenAt] : 0,
        );
        // Chỉ ghi đè khi file mới hơn — đúng với chủ ý "trộn, không đè lùi".
        if (srcSeen > dstSeen) {
          dstMovie[ep.key] = srcEntry;
          updated++;
        }
      }
      dst[movie.key] = dstMovie;
    }
    await _sp.setString(_key(source), jsonEncode(_pruned(dst)));
    return updated;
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

  /// Giữ [_maxEntries] tập được đụng tới gần nhất, bỏ phần còn lại.
  JsonMap _pruned(JsonMap table) {
    final all = <({String movieId, String key, int seenAt, dynamic entry})>[
      for (final movie in table.entries)
        for (final entry in (_movie(movie.value) ?? const {}).entries)
          (
            movieId: movie.key,
            key: entry.key,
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
      (kept[e.movieId] ??= {})[e.key] = e.entry;
    }
    return kept;
  }
}
